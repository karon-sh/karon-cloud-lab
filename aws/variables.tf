variable "aws_region" {
  description = "AWS region for the ephemeral Karon cloud lab"
  type        = string
  default     = "eu-west-2"
}

variable "allowed_cidr" {
  description = "Your public IP/32 allowed to access Karon console & SSH (auto-injected by Makefile)"
  type        = string
}

variable "extra_agent_cidrs" {
  description = "Optional extra CIDRs (e.g. GCP VM IP/32) allowed to submit agent snapshots to karon-server"
  type        = list(string)
  default     = []
}

variable "karon_version" {
  description = "Published Karon release tag / container tag to test (e.g. v2.0.0 or latest)"
  type        = string
  default     = "v2.0.0"
}

variable "enable_rhel_target" {
  description = "Spin up a real Red Hat Enterprise Linux 9 EC2 (SELinux Enforcing + RPM + RHEL EOL check)"
  type        = bool
  default     = true
}

variable "enable_k3s" {
  description = "Spin up a fast 3-min real k3s Kubernetes cluster + published OCI Helm chart DaemonSet"
  type        = bool
  default     = true
}

variable "enable_windows_iis" {
  description = "Spin up a real Windows Server 2022 + IIS + .NET EC2 bootstrapped via https://karon.sh/install.ps1"
  type        = bool
  default     = true
}

variable "enable_aws_lambda" {
  description = "Deploy 2 real AWS Lambda functions (Node 20 + Python 3.12) for agentless Lambda discovery"
  type        = bool
  default     = true
}

variable "enable_mainframe" {
  description = "Spin up a real IBM Z (linux/s390x) compiled GnuCOBOL ELF + z/OSMF LPAR lab target"
  type        = bool
  default     = true
}

variable "enable_polyglot" {
  description = "Spin up a polyglot Top-10 languages + SPA/CDN + datastores + legacy POSIX probe target"
  type        = bool
  default     = true
}
