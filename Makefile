AWS_PROFILE ?= karon-lab
AWS_REGION  ?= eu-west-2
GCP_REGION  ?= europe-west2

.PHONY: up-aws plan-aws verify-aws trigger-drift down-aws outputs-aws audit-orphans-aws up-gcp deploy-gke down-gcp audit-orphans-gcp up-azure-infra sync-aws-peers up-azure down-azure

detect-ip:
	@curl -fsSL https://checkip.amazonaws.com | tr -d '\r\n'

up-aws:
	@MY_IP="$$(curl -fsSL https://checkip.amazonaws.com | tr -d '\r\n')"; \
	echo "==> Locking AWS lab security groups strictly to $${MY_IP}/32"; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws init -upgrade=false; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws apply -auto-approve \
		-var="aws_region=$(AWS_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32"
	@echo ""
	@echo "==> Lab provisioned! Wait ~2–4 minutes for cloud-init & Windows IIS user-data, then run:"
	@echo "    make verify-aws"

plan-aws:
	@MY_IP="$$(curl -fsSL https://checkip.amazonaws.com | tr -d '\r\n')"; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws init -upgrade=false; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws plan \
		-var="aws_region=$(AWS_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32"

outputs-aws:
	@AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output

verify-aws:
	@URL="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_console_url)"; \
	API_KEY="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_api_key)"; \
	./scripts/verify-cloud.sh "$$URL" "$$API_KEY"

trigger-drift:
	@IP="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -json targets | jq -r '.ubuntu_2404')"; \
	URL="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_console_url)"; \
	API_KEY="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_api_key)"; \
	bash ./scripts/trigger-drift.sh "$$IP" "$$URL" "$$API_KEY"

down-aws:
	@MY_IP="$$(curl -fsSL https://checkip.amazonaws.com 2>/dev/null | tr -d '\r\n' || echo 127.0.0.1)"; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws destroy -auto-approve \
		-var="aws_region=$(AWS_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32"
	@echo "==> Running post-destroy billing-leak audit..."
	@AWS_PROFILE=$(AWS_PROFILE) AWS_REGION=$(AWS_REGION) ./scripts/audit-orphans.sh aws

audit-orphans-aws:
	@AWS_PROFILE=$(AWS_PROFILE) AWS_REGION=$(AWS_REGION) ./scripts/audit-orphans.sh aws

ENABLE_GKE ?= false

up-gcp:
	@if [ -z "$(GCP_PROJECT)" ]; then echo "ERROR: pass GCP_PROJECT=<your-project-id>"; exit 1; fi
	@MY_IP="$$(curl -fsSL https://checkip.amazonaws.com | tr -d '\r\n')"; \
	SERVER_URL="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_server_url 2>/dev/null || echo '$(KARON_SERVER_URL)')"; \
	API_KEY="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_api_key 2>/dev/null || echo '$(KARON_API_KEY)')"; \
	tofu -chdir=gcp init -upgrade=false; \
	tofu -chdir=gcp apply -auto-approve \
		-var="gcp_project=$(GCP_PROJECT)" \
		-var="gcp_region=$(GCP_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32" \
		-var="karon_server_url=$${SERVER_URL}" \
		-var="karon_api_key=$${API_KEY}" \
		-var="enable_gke=$(ENABLE_GKE)"
	@GCP_IP="$$(tofu -chdir=gcp output -raw gcp_vm_public_ip)"; \
	MY_IP="$$(curl -fsSL https://checkip.amazonaws.com | tr -d '\r\n')"; \
	echo "==> Opening AWS karon-server SG to GCP VM $${GCP_IP}/32 for cross-cloud reporting..."; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws apply -auto-approve \
		-var="aws_region=$(AWS_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32" \
		-var="extra_agent_cidrs=[\"$${GCP_IP}/32\"]"

down-gcp:
	@if [ -z "$(GCP_PROJECT)" ]; then echo "ERROR: pass GCP_PROJECT=<your-project-id>"; exit 1; fi
	@MY_IP="$$(curl -fsSL https://checkip.amazonaws.com 2>/dev/null | tr -d '\r\n' || echo 127.0.0.1)"; \
	tofu -chdir=gcp destroy -auto-approve \
		-var="gcp_project=$(GCP_PROJECT)" \
		-var="gcp_region=$(GCP_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32" \
		-var="karon_server_url=http://127.0.0.1:8080" \
		-var="karon_api_key=destroy-placeholder"
	@GCP_PROJECT=$(GCP_PROJECT) GCP_REGION=$(GCP_REGION) ./scripts/audit-orphans.sh gcp

audit-orphans-gcp:
	@if [ -z "$(GCP_PROJECT)" ]; then echo "ERROR: pass GCP_PROJECT=<your-project-id>"; exit 1; fi
	@GCP_PROJECT=$(GCP_PROJECT) GCP_REGION=$(GCP_REGION) ./scripts/audit-orphans.sh gcp

up-azure-infra:
	@SUB_ID="$${AZURE_SUBSCRIPTION_ID:-$$(az account show --query id -o tsv)}"; \
	if [ -z "$$SUB_ID" ]; then echo "ERROR: run 'az login' first or pass AZURE_SUBSCRIPTION_ID=..."; exit 1; fi; \
	MY_IP="$$(curl -fsSL https://checkip.amazonaws.com | tr -d '\r\n')"; \
	SERVER_URL="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_server_url 2>/dev/null || echo '$(KARON_SERVER_URL)')"; \
	API_KEY="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_api_key 2>/dev/null || echo '$(KARON_API_KEY)')"; \
	tofu -chdir=azure init -upgrade=false; \
	tofu -chdir=azure apply -auto-approve \
		-var="azure_subscription_id=$$SUB_ID" \
		-var="allowed_cidr=$${MY_IP}/32" \
		-var="karon_server_url=$${SERVER_URL}" \
		-var="karon_api_key=$${API_KEY}"

deploy-gke:
	@if [ -z "$(GCP_PROJECT)" ]; then echo "ERROR: pass GCP_PROJECT=<your-project-id>"; exit 1; fi
	@SERVER_URL="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_server_url 2>/dev/null || echo '$(KARON_SERVER_URL)')"; \
	API_KEY="$$(AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws output -raw karon_api_key 2>/dev/null || echo '$(KARON_API_KEY)')"; \
	bash ./scripts/deploy-gke.sh "$(GCP_PROJECT)" "$(GCP_REGION)-a" "karon-lab-gke" "$$SERVER_URL" "$$API_KEY" "2.0.0"

sync-aws-peers:
	@MY_IP="$$(curl -fsSL https://checkip.amazonaws.com | tr -d '\r\n')"; \
	GCP_IP="$$(tofu -chdir=gcp output -raw gcp_vm_public_ip 2>/dev/null | grep -E '^[0-9]+(\.[0-9]+){3}$$' || true)"; \
	AZ_IP="$$(tofu -chdir=azure output -raw azure_vm_public_ip 2>/dev/null | grep -E '^[0-9]+(\.[0-9]+){3}$$' || true)"; \
	GKE_IPS=""; \
	if [ -n "$(GCP_PROJECT)" ]; then \
		TOKEN="$$(gcloud auth application-default print-access-token 2>/dev/null || true)"; \
		if [ -n "$$TOKEN" ]; then \
			GKE_IPS="$$(curl -fsS -H "Authorization: Bearer $$TOKEN" "https://compute.googleapis.com/compute/v1/projects/$(GCP_PROJECT)/zones/$(GCP_REGION)-a/instances" 2>/dev/null | jq -r '.items[]? | select(.name | startswith("gke-karon-lab-gke")) | .networkInterfaces[0].accessConfigs[0].natIP // empty' || true)"; \
		fi; \
	fi; \
	CIDRS=(); \
	[ -n "$$GCP_IP" ] && CIDRS+=("\"$${GCP_IP}/32\""); \
	[ -n "$$AZ_IP" ] && CIDRS+=("\"$${AZ_IP}/32\""); \
	for ip in $$GKE_IPS; do \
		echo "$$ip" | grep -qE '^[0-9]+(\.[0-9]+){3}$$' && CIDRS+=("\"$${ip}/32\""); \
	done; \
	JOINED="$$(IFS=,; echo "$${CIDRS[*]}")"; \
	echo "==> Opening AWS karon-server SG to operator $${MY_IP}/32 + cross-cloud agents [$${JOINED}]"; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws apply -auto-approve \
		-target=aws_security_group.karon_server \
		-target=aws_security_group.targets \
		-var="aws_region=$(AWS_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32" \
		-var="extra_agent_cidrs=[$${JOINED}]"

up-azure: up-azure-infra sync-aws-peers

down-azure:
	@SUB_ID="$${AZURE_SUBSCRIPTION_ID:-$$(az account show --query id -o tsv)}"; \
	MY_IP="$$(curl -fsSL https://checkip.amazonaws.com 2>/dev/null | tr -d '\r\n' || echo 127.0.0.1)"; \
	tofu -chdir=azure destroy -auto-approve \
		-var="azure_subscription_id=$$SUB_ID" \
		-var="allowed_cidr=$${MY_IP}/32" \
		-var="karon_server_url=http://127.0.0.1:8080" \
		-var="karon_api_key=destroy-placeholder"
	@echo "==> Verifying Azure Resource Group deleted..."
	@az group show --name karon-cloud-lab-rg >/dev/null 2>&1 && echo "[LEAK] karon-cloud-lab-rg still exists!" || echo "[CLEAN] Azure karon-cloud-lab-rg deleted ($0/hr idle)!"
