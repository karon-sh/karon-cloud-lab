# Karon Cloud Lab — Ephemeral Multi-Cloud Real-World Verification

On-command **tear-up → verify → tear-down** OpenTofu testbed that runs Karon (`v1.2.0`+ published installers, binaries, Docker images, and OCI Helm chart) against **real segregated cloud infrastructure** on **AWS** and **GCP** with **zero seeded demo data**.

## What This Proves for Real

| Cloud | Target | Real Workload & Karon Mechanism Tested |
|---|---|---|
| **AWS** | `karon-server` EC2 | `ghcr.io/karon-sh/karon-server` + **PostgreSQL 16** + **Anchore Grype** + Bearer API auth (`KARON_SEED_DEMO=false`) |
| **AWS** | Ubuntu 24.04 EC2 | Real `karon.sh/install.sh` (hardened systemd `User=karon`), Node.js + Python apps with real CVEs, live TCP connection to Postgres, **Nginx HTTPS cert expiring in 10 days** |
| **AWS** | Amazon Linux 2023 EC2 | Real `karon.sh/install.sh`, Java OpenJDK process + real `pom.xml` (`log4j-core 2.14.1` — **CISA KEV**), Go binary |
| **AWS** | Rocky Linux 9 EC2 (**SELinux Enforcing**) | Real RHEL-family RPM OS packages + SELinux AVC verification of `karon-agent` |
| **AWS** | Real Kubernetes (`k3s` default, or `enable_eks=true`) | Real K8s Deployments + `helm install karon oci://ghcr.io/karon-sh/charts/karon` DaemonSet pod auto-attribution |
| **AWS** | Windows Server 2022 + IIS | Real `karon.sh/install.ps1`, IIS site `StorePOSGateway`, `.NET` / NuGet `packages.lock.json`, Scheduled Task |
| **AWS** | Real AWS Lambda (Node 20 + Python 3.12) | Agentless AWS Lambda collector (`--aws-region` / `--aws-lambda-only`) |
| **GCP** | GCE Linux VM + Real Cloud Run + optional GKE | Multi-cloud federation reporting straight into the same central `karon-server` |

## Zero-Surprise Cost Design
- **No NAT Gateways**, **No Load Balancers** — uses public subnets with Security Groups / Firewalls strictly locked to your current public IP (`/32`) + internal VPC CIDR.
- Default AWS full run (Ubuntu + AL2023 + Rocky + k3s + Windows IIS + Lambda + karon-server): **~$0.15/hr** (~$0.30 per 2-hour test session; covered by AWS $100–$200 Free credits).
- Always run `make down-aws` / `make down-gcp` + `make audit-orphans-aws` when finished so idle cost is **$0.00**.

## Quick Start

```bash
# 1. Configure isolated AWS profile (use karon-lab-tofu IAM user, NEVER root keys)
aws configure --profile karon-lab

# 2. Spin up AWS real-world estate (~3–5 min)
make up-aws

# 3. Run real black-box E2E assertions against live karon-server
make verify-aws

# 4. Open live Console in browser (URL printed by make up-aws)

# 5. Tear down everything cleanly & audit for zero orphaned billable resources
make down-aws
make audit-orphans-aws
```

### Optional Toggles (`aws/terraform.tfvars`)
```hcl
enable_windows_iis = true   # Windows Server 2022 + IIS (adds ~4 min boot, ~$0.06/hr)
enable_k3s         = true   # Fast 3-min real K8s + OCI Helm chart (~$0.02/hr, works on AWS Free Plan)
enable_eks         = false  # Managed Amazon EKS (~12 min create, $0.10/hr control plane; requires Paid Plan)
enable_aws_lambda  = true   # 2 real AWS Lambda functions ($0 Free Tier)
```
