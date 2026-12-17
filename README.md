# Karon Cloud Lab — Ephemeral Multi-Cloud, Mainframe & Polyglot Verification

[![License: Apache-2.0](https://img.shields.io/badge/License-Apache_2.0-indigo.svg)](./LICENSE)
[![Karon Core](https://img.shields.io/badge/Karon_Repo-karon--sh%2Fkaron-06b6d4.svg)](https://github.com/karon-sh/karon)
[![OpenTofu](https://img.shields.io/badge/IaC-OpenTofu-ffda18.svg)](https://opentofu.org/)

On-command **tear-up → verify → tear-down** OpenTofu lab that proves **[Karon](https://karon.sh)** (`v1.2.0`+ published installers, static binaries, Docker images, and OCI Helm chart) running **for real** against segregated **AWS + GCP + Managed GKE + Azure + Windows Server IIS + RHEL 9 SELinux + IBM Z (`s390x`) COBOL + IBM z/OSMF + Top-10 Polyglot Languages** infrastructure — with **zero seeded demo data (`KARON_SEED_DEMO=false`)**.

> **Why this repo exists:** Static claims are cheap. Anyone can clone this repository, spin up 15 real hosts across 3 clouds + emulated IBM Z `s390x` in ~5 minutes for **~$0.25**, watch live production telemetry stream into a single central `karon-server`, and destroy everything cleanly back to **$0.00/hr**.

---

## Verified Live Run (Zero Seeded Demo Data)

Every screenshot below was captured directly from this OpenTofu stack running live across **AWS (`eu-west-2`), GCP (`europe-west2`), and Azure (`ukwest`)**:

- **15 real hosts** across **10 platforms** (`aws`, `aws-lambda`, `gcp`, `gcp-serverless`, `azure`, `azure-functions`, `kubernetes` [AWS k3s + GCP GKE COS], `ibm-z`, `ibm-zos`, `windows`)
- **48 applications** · **114 live processes** across **21 distinct runtimes**
- **4,837 CycloneDX 1.5 SBOM libraries** · **599 CVE instances (471 unique CVEs)** · **3 CISA KEVs** (Log4Shell + Spring4Shell) · **1 expiring Nginx TLS cert** · **7 live TCP attack-path edges**

![Karon Live Landscape Overview — 48 Apps, 15 Real Hosts, 4,837 SBOM Libraries, 471 Unique CVEs](./docs/screenshots/overview-15-hosts.png)

![All 21 Live Runtimes Discovered Simultaneously](./docs/screenshots/runtimes-21-live.png)

![Live Visual Attack-Path Graph — 2 Datastores, 7 TCP Edges, 4 Blast-Radius Paths](./docs/screenshots/attack-path-graph.png)

![Legacy & EOL Radar — IBM z/OS 2.4 EOL, CICS 5.5, Enterprise COBOL 6.2, Db2 12.1](./docs/screenshots/mainframe-legacy-eol.png)

---

## What This Lab Provisions & Verifies

| Cloud / Stack | Target Resource | Real Workloads & Karon Mechanisms Tested |
|---|---|---|
| **AWS** (`eu-west-2`) | `karon-lab-server` (`t3.small`) | `ghcr.io/karon-sh/karon-server` + **PostgreSQL 16** + **Anchore Grype** + OSV.dev + CISA KEV + EPSS (`KARON_SEED_DEMO=false`) |
| **AWS** | `karon-lab-ubuntu-checkout` | `karon.sh/install.sh` (`User=karon` hardened systemd), Node 18 EOL, Python 3.12, **Nginx HTTPS cert expiring in 10 days**, live TCP edge to Postgres |
| **AWS** | `karon-lab-al2023-payments-jvm` | Amazon Linux 2023, OpenJDK 17 + Maven `pom.xml` (**3 live CISA KEVs**: `CVE-2021-44228` Log4Shell, `CVE-2021-45046`, `CVE-2022-22965` Spring4Shell) |
| **AWS** | `karon-lab-rhel9-core-erp` | Red Hat Enterprise Linux 9 (**SELinux Enforcing**), RPM OS SBOM, Python 3.9 EOL, zero SELinux denials |
| **AWS** | `karon-lab-win2022-iis` | Windows Server 2022 + IIS (`StorePOSGateway`), bootstrapped via `https://karon.sh/install.ps1` (`w3wp.exe` + Scheduled Task) |
| **AWS** | `karon-lab-k3s-cluster` | Real k3s Kubernetes + published OCI Helm chart `oci://ghcr.io/karon-sh/charts/karon` DaemonSet pod auto-attribution |
| **AWS** | 2 real AWS Lambdas | Node 20 (`karon-lab-orders-node-*`) + Python 3.12 (`karon-lab-billing-py-*`) via agentless `--aws-lambda-only` |
| **AWS (IBM Z)** | `karon-lab-ibm-z-mainframe` | Real `linux/s390x` QEMU container running published `karon-agent-linux-s390x` + compiled `s390x` **GnuCOBOL ELF** (`ledger-daemon` → `libcob.so.4`, backdated 5.3 yrs) + **IBM z/OSMF REST API** (`LPAR-EMU-Z15`: z/OS 2.4 EOL, CICS 5.5, Enterprise COBOL 6.2, Db2 12.1, MQ 9.3, Liberty) |
| **AWS (Polyglot)** | `karon-lab-polyglot-fleet` | Single shared VM (`app_mappings`) running real **Rust 1.75 (Axum)**, **PHP 8.3 (Laravel)**, **Ruby 3.2 (Rails)**, **Elixir/BEAM (Phoenix)**, **C++ 13 (Conan)**, **Kotlin (Ktor)**, **Scala (Akka)**, **Linux .NET 8**, **Apache 2.4 + Static SPA/CDN** (`jQuery 3.4.1`, `Axios 0.21.1`, `Lodash 4.17.15`, `AngularJS 1.7.8`), **Redis**, **PostgreSQL**, plus zero-dependency **`scripts/karon-legacy-probe.sh`** |
| **GCP** (`europe-west2`) | `karon-lab-gcp-catalog-vm` + Cloud Run | Debian 12 GCE VM (`karon.sh/install.sh`) + agentless Cloud Run discovery (`karon-lab-catalog-api`) via GCE Metadata OAuth2 token |
| **GCP (Managed K8s)** | `karon-lab-gke` (zonal, free control plane) | Real **Managed GKE** (`Container-Optimized OS`) + `oci://ghcr.io/karon-sh/charts/karon` DaemonSet (`scripts/deploy-gke.sh`) streaming into AWS `karon-server` |
| **Azure** (`ukwest`) | `karon-lab-azure-store-vm` | Ubuntu 24.04 (`Standard_D2as_v7`) + System-Assigned Managed Identity (`Reader` role) for zero-credential agentless Azure IMDS discovery |

![Multi-Cloud and Mainframe Hosts Inventory](./docs/screenshots/hosts-triple-cloud.png)

---

## Zero-Surprise Cost & Security Guardrails

- **No NAT Gateways, No Load Balancers**: Public subnets with AWS Security Groups / Azure NSG locked strictly to your current public IP (`/32`) + internal VPC CIDR + cross-cloud agent IPs.
- **No hardcoded credentials or state**: All SSH keys, API tokens, and DB passwords are generated ephemerally via `tls_private_key` / `random_password` and gitignored (`.lab-secrets/`, `*.tfstate*`).
- **Low cost**: Full AWS estate runs ~$0.18/hr (~$0.35 for a 2-hour session, covered by AWS Free credits); GCP zonal GKE control plane is free (1× `e2-medium` node ~$0.03/hr); Azure 1× VM covered by Azure Free credits.
- **Zero-leak teardown**: Every cloud has a `make down-*` target plus post-destroy orphan audits (`scripts/audit-orphans.sh`) to guarantee **$0.00/hr** idle cost.

---

## Quick Start

### Prerequisites
- `opentofu` (`tofu`), `jq`, `curl`
- Cloud CLIs configured against **dedicated sandbox accounts** (`aws` profile `karon-lab`, `gcloud auth application-default login`, `az login`), plus `kubectl` + `helm` for GKE.

### 1. Spin Up AWS (Server + Linux + RHEL 9 SELinux + Windows IIS + k3s + Lambdas + IBM Z + Polyglot)
```bash
make up-aws
# Wait ~3-5 min for cloud-init & Windows IIS, then verify:
make verify-aws
```

### 2. Add GCP (GCE Debian 12 + Cloud Run + Managed GKE)
```bash
make up-gcp GCP_PROJECT=<your-gcp-project> ENABLE_GKE=true
make deploy-gke GCP_PROJECT=<your-gcp-project>
```

### 3. Add Azure (`ukwest` VM + Managed Identity) & Sync Cross-Cloud Firewall
```bash
make up-azure
make sync-aws-peers GCP_PROJECT=<your-gcp-project>
```
> Switching Wi-Fi or changing IP? Re-run `make sync-aws-peers GCP_PROJECT=<your-gcp-project>` (~5 seconds) to re-whitelist your new IP in-place.

### 4. Tear Down Everything to $0.00/hr
```bash
make down-azure
make down-gcp GCP_PROJECT=<your-gcp-project>
make down-aws
```

---

## Optional AWS Feature Toggles (`aws/variables.tf`)

```hcl
enable_rhel_target = true  # RHEL 9 SELinux Enforcing
enable_k3s         = true  # k3s Kubernetes + OCI Helm chart
enable_windows_iis = true  # Windows Server 2022 + IIS (install.ps1)
enable_aws_lambda  = true  # 2 real AWS Lambda functions
enable_mainframe   = true  # IBM Z s390x GnuCOBOL ELF + z/OSMF LPAR
enable_polyglot    = true  # Rust, PHP, Ruby, Elixir, C++, Kotlin, Scala, .NET 8, Apache SPA/CDN, Redis, Postgres, POSIX probe
```

## License

Apache License 2.0 — see [LICENSE](./LICENSE).
