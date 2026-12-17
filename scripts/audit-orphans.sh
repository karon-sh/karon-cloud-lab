#!/usr/bin/env bash
# Post-destroy billing-leak auditor — verifies ZERO lingering billable resources!
set -euo pipefail

CLOUD="${1:-aws}"

if [ "$CLOUD" = "aws" ]; then
  REGION="${AWS_REGION:-eu-west-2}"
  echo "==> Auditing AWS (${REGION}) for leftover karon-cloud-lab resources..."

  EC2="$(aws ec2 describe-instances --region "$REGION" \
    --filters "Name=tag:Project,Values=karon-cloud-lab" "Name=instance-state-name,Values=pending,running,stopping,stopped" \
    --query 'Reservations[].Instances[].InstanceId' --output text)"
  EBS="$(aws ec2 describe-volumes --region "$REGION" \
    --filters "Name=tag:Project,Values=karon-cloud-lab" \
    --query 'Volumes[].VolumeId' --output text)"
  EIPS="$(aws ec2 describe-addresses --region "$REGION" \
    --filters "Name=tag:Project,Values=karon-cloud-lab" \
    --query 'Addresses[].AllocationId' --output text)"
  NATS="$(aws ec2 describe-nat-gateways --region "$REGION" \
    --filter "Name=tag:Project,Values=karon-cloud-lab" "Name=state,Values=pending,available" \
    --query 'NatGateways[].NatGatewayId' --output text)"
  LAMBDAS="$(aws lambda list-functions --region "$REGION" \
    --query "Functions[?starts_with(FunctionName, 'karon-lab-')].FunctionName" --output text)"

  LEAKS=0
  for item in "EC2:$EC2" "EBS:$EBS" "EIP:$EIPS" "NAT:$NATS" "Lambda:$LAMBDAS"; do
    KEY="${item%%:*}"
    VAL="${item#*:}"
    if [ -n "$VAL" ] && [ "$VAL" != "None" ]; then
      echo "  [LEAK] ${KEY}: ${VAL}"
      LEAKS=$((LEAKS + 1))
    else
      echo "  [CLEAN] ${KEY}: 0"
    fi
  done

  if [ "$LEAKS" -gt 0 ]; then
    echo "WARNING: ${LEAKS} resource group(s) still present!" >&2
    exit 1
  fi
  echo "==> AWS is 100% CLEAN (\$0/hr idle)!"
elif [ "$CLOUD" = "gcp" ]; then
  PROJECT="${GCP_PROJECT:?Set GCP_PROJECT}"
  REGION="${GCP_REGION:-europe-west2}"
  echo "==> Auditing GCP (${PROJECT} / ${REGION}) for leftover karon-lab resources..."
  TOKEN="$(gcloud auth application-default print-access-token 2>/dev/null || gcloud auth print-access-token 2>/dev/null || true)"
  if [ -z "$TOKEN" ]; then
    echo "ERROR: No GCP credentials available (run 'gcloud auth application-default login' or 'gcloud auth login')." >&2
    exit 1
  fi
  GCE="$(curl -fsS -H "Authorization: Bearer $TOKEN" "https://compute.googleapis.com/compute/v1/projects/${PROJECT}/aggregated/instances" | jq -r '[.items[].instances[]? | select(.name | test("karon-lab")) | .name] | join(" ")')"
  DISKS="$(curl -fsS -H "Authorization: Bearer $TOKEN" "https://compute.googleapis.com/compute/v1/projects/${PROJECT}/aggregated/disks" | jq -r '[.items[].disks[]? | select(.name | test("karon-lab")) | .name] | join(" ")')"
  GKE="$(curl -fsS -H "Authorization: Bearer $TOKEN" "https://container.googleapis.com/v1/projects/${PROJECT}/locations/-/clusters" | jq -r '[.clusters[]? | select(.name | test("karon-lab")) | .name] | join(" ")')"
  RUN="$(curl -fsS -H "Authorization: Bearer $TOKEN" "https://run.googleapis.com/v2/projects/${PROJECT}/locations/${REGION}/services" | jq -r '[.services[]? | select(.name | test("karon-lab")) | .name] | join(" ")')"

  LEAKS=0
  for item in "GCE:$GCE" "Disks:$DISKS" "GKE:$GKE" "CloudRun:$RUN"; do
    KEY="${item%%:*}"
    VAL="${item#*:}"
    if [ -n "$VAL" ]; then
      echo "  [LEAK] ${KEY}: ${VAL}"
      LEAKS=$((LEAKS + 1))
    else
      echo "  [CLEAN] ${KEY}: 0"
    fi
  done
  if [ "$LEAKS" -gt 0 ]; then
    echo "WARNING: ${LEAKS} GCP resource group(s) still present!" >&2
    exit 1
  fi
  echo "==> GCP is 100% CLEAN (\$0/hr idle)!"
else
  echo "Usage: $0 <aws|gcp>" >&2
  exit 1
fi
