#!/usr/bin/env bash
# Deploy real sample workloads + Karon's published OCI Helm chart onto the GKE cluster
# Uses Application Default Credentials (ADC) so it works immediately after `gcloud auth application-default login`.
set -euo pipefail

PROJECT="${1:?Usage: deploy-gke.sh <gcp-project> <zone> <cluster-name> <karon-server-url> <karon-api-key> [karon-image-tag]}"
ZONE="${2:-europe-west2-a}"
CLUSTER="${3:-karon-lab-gke}"
SERVER_URL="${4:?Missing karon-server-url}"
API_KEY="${5:?Missing karon-api-key}"
IMAGE_TAG="${6:-2.0.0}"

TOKEN="$(gcloud auth application-default print-access-token)"

echo "==> Fetching GKE cluster endpoint & CA for ${PROJECT}/${ZONE}/${CLUSTER}..."
CLUSTER_JSON="$(curl -fsS -H "Authorization: Bearer ${TOKEN}" \
  "https://container.googleapis.com/v1/projects/${PROJECT}/locations/${ZONE}/clusters/${CLUSTER}")"

ENDPOINT="$(echo "$CLUSTER_JSON" | jq -r '.endpoint')"
CA_DATA="$(echo "$CLUSTER_JSON" | jq -r '.masterAuth.clusterCaCertificate')"

if [ -z "$ENDPOINT" ] || [ "$ENDPOINT" = "null" ]; then
  echo "ERROR: Could not fetch GKE cluster endpoint." >&2
  exit 1
fi

KUBECONFIG_TMP="$(mktemp /tmp/karon-gke-kubeconfig.XXXXXX)"
trap 'rm -f "$KUBECONFIG_TMP"' EXIT
chmod 600 "$KUBECONFIG_TMP"

cat >"$KUBECONFIG_TMP" <<EOF
apiVersion: v1
kind: Config
clusters:
- name: gke-lab
  cluster:
    server: https://${ENDPOINT}
    certificate-authority-data: ${CA_DATA}
contexts:
- name: gke-lab
  context:
    cluster: gke-lab
    user: adc
current-context: gke-lab
users:
- name: adc
  user:
    token: ${TOKEN}
EOF

export KUBECONFIG="$KUBECONFIG_TMP"

echo "==> Verifying GKE nodes..."
kubectl get nodes -o wide

echo "==> Deploying real Node.js + Python workloads into namespace gcp-retail..."
kubectl create namespace gcp-retail --dry-run=client -o yaml | kubectl apply -f -

cat <<'EOF' | kubectl apply -f -
apiVersion: apps/v1
kind: Deployment
metadata:
  name: gke-checkout-node
  namespace: gcp-retail
spec:
  replicas: 1
  selector:
    matchLabels: { app: gke-checkout-node }
  template:
    metadata:
      labels: { app: gke-checkout-node, team: gcp-checkout }
    spec:
      containers:
        - name: api
          image: node:20-alpine
          command:
            - sh
            - -c
            - |
              mkdir -p /app
              cat >/app/package-lock.json <<'PKG'
              {
                "name": "gke-checkout-node",
                "lockfileVersion": 3,
                "packages": {
                  "": { "name": "gke-checkout-node", "version": "1.0.0" },
                  "node_modules/lodash": { "version": "4.17.15", "license": "MIT" },
                  "node_modules/minimist": { "version": "1.2.5", "license": "MIT" }
                }
              }
              PKG
              cat >/app/server.js <<'JS'
              require('http').createServer((q, s) => s.end('gke-checkout-node ok')).listen(8080);
              JS
              cd /app && exec node /app/server.js
          ports: [{ containerPort: 8080 }]
---
apiVersion: v1
kind: Service
metadata:
  name: gke-checkout-node
  namespace: gcp-retail
spec:
  selector: { app: gke-checkout-node }
  ports: [{ port: 8080, targetPort: 8080 }]
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: gke-pricing-py
  namespace: gcp-retail
spec:
  replicas: 1
  selector:
    matchLabels: { app: gke-pricing-py }
  template:
    metadata:
      labels: { app: gke-pricing-py, team: gcp-pricing }
    spec:
      containers:
        - name: svc
          image: python:3.11-slim
          command:
            - sh
            - -c
            - |
              mkdir -p /app
              printf 'urllib3==1.26.4\nFlask==2.0.1\n' >/app/requirements.txt
              cat >/app/app.py <<'PY'
              import http.server
              http.server.HTTPServer(("0.0.0.0", 8081), http.server.SimpleHTTPRequestHandler).serve_forever()
              PY
              cd /app && exec python3 /app/app.py
          ports: [{ containerPort: 8081 }]
EOF

echo "==> Installing Karon REAL published OCI Helm chart onto GKE..."
kubectl create namespace karon-system --dry-run=client -o yaml | kubectl apply -f -
kubectl -n karon-system create secret generic karon-agent-auth \
  --from-literal=api-key="${API_KEY}" \
  --dry-run=client -o yaml | kubectl apply -f -

helm upgrade --install karon oci://ghcr.io/karon-sh/charts/karon \
  -n karon-system \
  --set server.enabled=false \
  --set agent.enabled=true \
  --set agent.image.tag="${IMAGE_TAG}" \
  --set agent.serverUrl="${SERVER_URL}" \
  --set agent.existingAuthSecret="karon-agent-auth" \
  --set agent.interval="30s" \
  --set agent.appName="gcp-gke-retail" \
  --set agent.env="prod" \
  --set agent.team="gcp-k8s"

echo "==> Waiting for Karon DaemonSet & sample pods on GKE..."
kubectl -n karon-system rollout status daemonset/karon-agent --timeout=120s || true
kubectl -n gcp-retail get pods -o wide
kubectl -n karon-system get pods -o wide
