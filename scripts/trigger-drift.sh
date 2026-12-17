#!/usr/bin/env bash
# Trigger a real live SBOM change on AWS checkout-api VM to demonstrate Karon v2.0.0 SBOM Drift Diff Viewer!
set -euo pipefail

UBUNTU_IP="${1:?Usage: trigger-drift.sh <ubuntu-vm-ip> <karon-console-url> <api-key>}"
CONSOLE_URL="${2:?Missing karon-console-url}"
API_KEY="${3:-}"
BASE_URL="${CONSOLE_URL%/app}"
SSH_KEY=".lab-secrets/karon-lab-aws.pem"

if [ ! -f "$SSH_KEY" ]; then
  echo "ERROR: SSH key not found at ${SSH_KEY} (run 'make up-aws' first)." >&2
  exit 1
fi

echo "==> Injecting real dependency drift in /srv/checkout-api/package-lock.json on ${UBUNTU_IP}..."
echo "    - Upgrade axios: 0.21.1 -> 1.7.7"
echo "    - Remove minimist@1.2.5"
echo "    - Add zod@3.23.8"

ssh -i "$SSH_KEY" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "ubuntu@${UBUNTU_IP}" 'sudo bash -s' <<'REMOTE'
set -euo pipefail
cat >/srv/checkout-api/package-lock.json <<'EOF'
{
  "name": "checkout-api",
  "version": "2.5.0",
  "lockfileVersion": 3,
  "requires": true,
  "packages": {
    "": {
      "name": "checkout-api",
      "version": "2.5.0",
      "dependencies": {
        "lodash": "4.17.15",
        "axios": "1.7.7",
        "zod": "3.23.8"
      }
    },
    "node_modules/lodash": { "version": "4.17.15", "license": "MIT" },
    "node_modules/axios": { "version": "1.7.7", "license": "MIT" },
    "node_modules/zod": { "version": "3.23.8", "license": "MIT" }
  }
}
EOF
systemctl restart karon-agent
REMOTE

echo "==> Waiting 8s for karon-agent sweep to land on karon-server..."
sleep 8

AUTH_HEADER=()
[ -n "$API_KEY" ] && AUTH_HEADER=(-H "Authorization: Bearer ${API_KEY}")

echo "==> Live SBOM Drift Diff (GET /api/v1/apps/checkout-api::prod/sbom-diff):"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/apps/checkout-api%3A%3Aprod/sbom-diff" | jq '{has_previous, added_count, upgraded_count, removed_count, unchanged_count, added, upgraded, removed}'
echo ""
echo "Open in console -> Applications -> checkout-api -> SBOM Drift Diff: ${CONSOLE_URL}"
