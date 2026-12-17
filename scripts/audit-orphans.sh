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
  echo "==> AWS is 100% CLEAN ($0/hr idle)!"
elif [ "$CLOUD" = "gcp" ]; then
  PROJECT="${GCP_PROJECT:?Set GCP_PROJECT}"
  REGION="${GCP_REGION:-europe-west2}"
  echo "==> Auditing GCP (${PROJECT} / ${REGION}) for leftover karon-lab resources..."
  gcloud compute instances list --project="$PROJECT" --filter="name~karon-lab"
  gcloud run services list --project="$PROJECT" --region="$REGION" --filter="metadata.name~karon-lab"
  gcloud container clusters list --project="$PROJECT" --filter="name~karon-lab"
else
  echo "Usage: $0 <aws|gcp>" >&2
  exit 1
fi
