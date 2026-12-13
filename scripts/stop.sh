#!/usr/bin/env bash

set -euo pipefail

RESOURCE_GROUP="rg-petclinic-dev-cin-001"
APP_VM="vm-petclinic-dev-cin-001"
JENKINS_VM="vm-jenkins-dev-cin-001"

echo "Deallocating Jenkins VM..."
az vm deallocate \
    --resource-group "$RESOURCE_GROUP" \
    --name "$JENKINS_VM"

echo "Deallocating application VM..."
az vm deallocate \
    --resource-group "$RESOURCE_GROUP" \
    --name "$APP_VM"

echo "VM deallocation completed."

az vm list \
    --resource-group "$RESOURCE_GROUP" \
    --show-details \
    --query "[].{VM:name,Status:powerState}" \
    --output table
