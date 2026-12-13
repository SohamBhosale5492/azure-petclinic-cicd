#!/usr/bin/env bash

set -euo pipefail

RESOURCE_GROUP="rg-petclinic-dev-cin-001"
APP_VM="vm-petclinic-dev-cin-001"
JENKINS_VM="vm-jenkins-dev-cin-001"

echo "Starting application VM..."
az vm start \
    --resource-group "$RESOURCE_GROUP" \
    --name "$APP_VM"

echo "Starting Jenkins VM..."
az vm start \
    --resource-group "$RESOURCE_GROUP" \
    --name "$JENKINS_VM"

echo "VM startup completed."

az vm list \
    --resource-group "$RESOURCE_GROUP" \
    --show-details \
    --query "[].{VM:name,Status:powerState}" \
    --output tableō

