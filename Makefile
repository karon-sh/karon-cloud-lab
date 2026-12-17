AWS_PROFILE ?= karon-lab
AWS_REGION  ?= eu-west-2
GCP_REGION  ?= europe-west2

.PHONY: up-aws plan-aws verify-aws down-aws outputs-aws audit-orphans-aws up-gcp down-gcp audit-orphans-gcp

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

down-aws:
	@MY_IP="$$(curl -fsSL https://checkip.amazonaws.com 2>/dev/null | tr -d '\r\n' || echo 127.0.0.1)"; \
	AWS_PROFILE=$(AWS_PROFILE) tofu -chdir=aws destroy -auto-approve \
		-var="aws_region=$(AWS_REGION)" \
		-var="allowed_cidr=$${MY_IP}/32"
	@echo "==> Running post-destroy billing-leak audit..."
	@AWS_PROFILE=$(AWS_PROFILE) AWS_REGION=$(AWS_REGION) ./scripts/audit-orphans.sh aws

audit-orphans-aws:
	@AWS_PROFILE=$(AWS_PROFILE) AWS_REGION=$(AWS_REGION) ./scripts/audit-orphans.sh aws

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
		-var="karon_api_key=$${API_KEY}"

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
