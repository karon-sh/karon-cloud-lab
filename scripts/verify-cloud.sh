#!/usr/bin/env bash
# Real Black-Box E2E Verification against live Cloud karon-server (ZERO seeded demo data!)
set -euo pipefail

CONSOLE_URL="${1:?Usage: verify-cloud.sh <console-url> <api-key>}"
API_KEY="${2:-}"
BASE_URL="${CONSOLE_URL%/app}"

AUTH_HEADER=()
if [ -n "$API_KEY" ]; then
  AUTH_HEADER=(-H "Authorization: Bearer ${API_KEY}")
fi

echo "==> Checking karon-server health at ${BASE_URL}/healthz ..."
for i in $(seq 1 40); do
  if curl -fsS --max-time 5 "${BASE_URL}/healthz" >/dev/null 2>&1; then
    echo "    ✓ /healthz OK"
    break
  fi
  if [ "$i" -eq 40 ]; then
    echo "ERROR: karon-server not reachable at ${BASE_URL}/healthz" >&2
    exit 1
  fi
  sleep 5
done

echo "==> Waiting for real cloud agents to report in..."
for attempt in $(seq 1 30); do
  OVERVIEW="$(curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/overview")"
  HOSTS="$(echo "$OVERVIEW" | jq -r '.total_hosts // .hosts // 0')"
  APPS="$(echo "$OVERVIEW" | jq -r '.total_apps // .apps // 0')"
  COMPS="$(echo "$OVERVIEW" | jq -r '.total_components // .components // 0')"
  VULNS="$(echo "$OVERVIEW" | jq -r '.total_vulnerabilities // .vulnerabilities // 0')"
  echo "    [poll ${attempt}/30] hosts=${HOSTS} apps=${APPS} sbom_components=${COMPS} vulns=${VULNS}"
  if [ "${HOSTS}" -ge 3 ] && [ "${COMPS}" -ge 5 ]; then
    break
  fi
  sleep 10
done

echo ""
echo "==> Triggering live OSV.dev + Anchore Grype + CISA KEV sync..."
curl -fsS -X POST "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/vulnerabilities/sync" >/dev/null || true
sleep 5

echo ""
echo "==================== REAL CLOUD DISCOVERY REPORT ===================="
echo "--- Overview ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/overview" | jq .

echo ""
echo "--- Discovered Applications ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/apps" | jq -r '.[] | "  • \(.name) [env=\(.environment) team=\(.team) hosts=\(.host_count // 1) vulns=\(.vuln_count // 0)]"'

echo ""
echo "--- Discovered Real Hosts & OS ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/hosts" | jq -r '.[] | "  • \(.hostname) | \(.os) \(.platform) \(.platform_version) (\(.arch)) | runtimes=\((.runtimes // []) | length)"'

echo ""
echo "--- Top Vulnerabilities (Real OSV + Grype + CISA KEV + In-Memory Loaded) ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/vulnerabilities" | jq -r '.[0:15][] | "  • \(.id) [\(.severity)] kev=\(.is_kev // false) loaded=\(.confirmed_loaded // false) apps=\(.affected_apps // 0)"'

echo ""
echo "--- v2.0.0 Confirmed Loaded in Memory (Passive /proc/maps & /proc/fd) ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/vulnerabilities?severity=LOADED" | jq -r '.[] | "  • [CONFIRMED LOADED] \(.id) [\(.severity)] kev=\(.is_kev // false) -> \([.blast_radius[] | select(.loaded_in_memory) | "\(.app_name):\(.package_name)@\(.installed_version)"] | join(", "))"'

echo ""
echo "--- v2.0.0 Top-3 Fixes Blast-Radius Impact Simulator ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/remediation/impact?limit=3" | jq -r '"  Headline: \(.summary.headline)", (.top_fixes[] | "  • #\(.rank) \(.package_name) (\(.ecosystem)) -> \(.recommended_version // "latest") | -KEVs:\(.kev_eliminated) -CVEs:\(.cves_eliminated) loaded:\(.confirmed_loaded_eliminated) paths_broken:\(.attack_paths_broken)")'

echo ""
echo "--- v2.0.0 Runtime Hardening Checks (Backend, AI, Supply Chain) ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/posture" | jq -r '(.check_counts // {}) | to_entries[] | "  • \(.key): \(.value)"'

echo ""
echo "--- v2.0.0 CycloneDX 1.5 ML-BOM (AI/LLM Models) ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/components?limit=2000" | jq -r '.[] | select(.type == "machine-learning-model") | "  • \(.app_name): \(.name) (\(.purl)) loaded=\(.loaded_in_memory // false)"'

echo ""
echo "--- v2.0.0 Backend / AI / K8s Control-Plane Runtimes ---"
curl -fsS "${AUTH_HEADER[@]}" "${BASE_URL}/api/v1/runtimes" | jq -r '.[] | select(.runtime | test("kafka|elasticsearch|opensearch|rabbitmq|haproxy|memcached|ollama|vllm|kubernetes|postgres|redis")) | "  • \(.runtime) \(.runtime_version) [eol=\(.eol_status // "unknown")] instances=\(.instance_count)"'

echo ""
echo "====================================================================="
echo "Open live console: ${CONSOLE_URL}"
