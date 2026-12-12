#!/bin/bash

set -Eeuo pipefail
umask 077

export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

APP_DIR="/opt/petclinic"
ACR_NAME="acrpetclinicdevcin001"
ACR_SUFFIX="g3g7gmcngxg0gycz"
ACR_SERVER="${ACR_NAME}-${ACR_SUFFIX}.azurecr.io"
HEALTH_URL="http://127.0.0.1:8080/actuator/health"

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 IMAGE_TAG"
    exit 1
fi

IMAGE_TAG="$1"

if [[ ! "$IMAGE_TAG" =~ ^[0-9]+-[a-f0-9]{7,40}$ ]]; then
    echo "Invalid image tag"
    exit 1
fi

NEW_IMAGE="${ACR_SERVER}/petclinic:${IMAGE_TAG}"

cd "$APP_DIR"

# Prevent simultaneous deployments
exec 9>"$APP_DIR/.deploy.lock"

if ! flock -n 9; then
    echo "Another deployment is already running"
    exit 1
fi

# Read the existing image without executing the .env file
PREVIOUS_IMAGE=$(sed -n 's/^PETCLINIC_IMAGE=//p' .env)

if [[ "$PREVIOUS_IMAGE" != "${ACR_SERVER}/petclinic:"* ]]; then
    echo "Invalid previous image reference"
    exit 1
fi

echo "Previous image: $PREVIOUS_IMAGE"
echo "New image: $NEW_IMAGE"

# Confirm that rollback is possible
docker image inspect "$PREVIOUS_IMAGE" >/dev/null

# Confirm that the existing deployment is healthy
curl -fsS --max-time 10 "$HEALTH_URL" >/dev/null

# Authenticate using the VM managed identity
az login --identity --output none

az acr login \
    --name "$ACR_NAME" \
    --suffix "$ACR_SUFFIX"

# Download new image before changing the application
if ! docker pull "$NEW_IMAGE"; then
    docker logout "$ACR_SERVER" || true
    echo "Image pull failed. Existing deployment unchanged."
    exit 1
fi

docker logout "$ACR_SERVER" || true

# Deploy only the application, without recreating MySQL
deploy_image() {
    PETCLINIC_IMAGE="$1" docker compose up \
        -d \
        --no-deps \
        --pull never \
        --wait \
        --wait-timeout 180 \
        app &&
    curl -fsS --max-time 10 "$HEALTH_URL"
}

# Persist the image reference only after successful deployment
persist_image() {
    local temp_file
    temp_file=$(mktemp "$APP_DIR/.env.XXXXXX") || return 1

    if sed "s|^PETCLINIC_IMAGE=.*|PETCLINIC_IMAGE=$1|" \
        .env > "$temp_file" &&
        mv -f "$temp_file" .env; then
        return 0
    fi

    rm -f "$temp_file"
    return 1
}

echo "Starting deployment"

if deploy_image "$NEW_IMAGE" && persist_image "$NEW_IMAGE"; then
    echo
    echo "DEPLOYMENT SUCCESSFUL"
    echo "Active image: $NEW_IMAGE"
    exit 0
fi

echo
echo "DEPLOYMENT FAILED"
echo "Starting automatic rollback"

if deploy_image "$PREVIOUS_IMAGE"; then
    echo
    echo "ROLLBACK SUCCESSFUL"
    echo "Restored image: $PREVIOUS_IMAGE"
else
    echo "ROLLBACK FAILED - manual intervention required"
    exit 2
fi

# Mark Jenkins build as failed even if rollback succeeds
exit 1
