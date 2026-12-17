# Ephemeral SSH keypair (stored gitignored in .lab-secrets/)
resource "tls_private_key" "lab" {
  algorithm = "ED25519"
}

resource "local_sensitive_file" "ssh_key" {
  content         = tls_private_key.lab.private_key_openssh
  filename        = "${path.module}/../.lab-secrets/karon-lab-aws.pem"
  file_permission = "0600"
}

resource "aws_key_pair" "lab" {
  key_name   = "karon-cloud-lab-${random_id.suffix.hex}"
  public_key = tls_private_key.lab.public_key_openssh
}

resource "random_id" "suffix" {
  byte_length = 3
}

resource "random_password" "karon_api_key" {
  length  = 32
  special = false
}

resource "random_password" "postgres_password" {
  length  = 24
  special = false
}

# Isolated VPC — ZERO NAT Gateways, ZERO Load Balancers (strict SG locked to allowed_cidr + VPC)
data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_vpc" "lab" {
  cidr_block           = "10.77.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = { Name = "karon-cloud-lab-vpc" }
}

resource "aws_internet_gateway" "lab" {
  vpc_id = aws_vpc.lab.id
  tags   = { Name = "karon-cloud-lab-igw" }
}

resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.lab.id
  cidr_block              = "10.77.1.0/24"
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = { Name = "karon-cloud-lab-public-a" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.lab.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.lab.id
  }

  tags = { Name = "karon-cloud-lab-public-rt" }
}

resource "aws_route_table_association" "public_a" {
  subnet_id      = aws_subnet.public_a.id
  route_table_id = aws_route_table.public.id
}

# Security Group for central karon-server + Postgres 16
resource "aws_security_group" "karon_server" {
  name        = "karon-cloud-lab-server-sg"
  description = "Allow Karon UI/API from operator IP & agents from lab VPC (+ optional GCP agents)"
  vpc_id      = aws_vpc.lab.id

  ingress {
    description = "SSH from operator IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  ingress {
    description = "Karon Console & API from operator IP, lab VPC, and optional GCP agents"
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = concat([var.allowed_cidr, aws_vpc.lab.cidr_block], var.extra_agent_cidrs)
  }

  ingress {
    description = "Postgres 16 from lab VPC workloads (for live TCP attack-path topology discovery)"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.lab.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Security Group for target Linux/Windows/k3s hosts
resource "aws_security_group" "targets" {
  name        = "karon-cloud-lab-targets-sg"
  description = "Allow SSH/RDP from operator IP & internal service-to-service traffic within VPC"
  vpc_id      = aws_vpc.lab.id

  ingress {
    description = "SSH from operator IP"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  ingress {
    description = "RDP from operator IP (Windows IIS target)"
    from_port   = 3389
    to_port     = 3389
    protocol    = "tcp"
    cidr_blocks = [var.allowed_cidr]
  }

  ingress {
    description = "Internal VPC service-to-service traffic (HTTP/HTTPS/Java/Node/Python)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = [aws_vpc.lab.cidr_block]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# Dynamic AMI lookups (zero Marketplace opt-in required!)
data "aws_ami" "ubuntu_2404" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["137112412989"] # Amazon

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "rhel_9" {
  count       = var.enable_rhel_target ? 1 : 0
  most_recent = true
  owners      = ["309956199498"] # Red Hat official

  filter {
    name   = "name"
    values = ["RHEL-9.*_HVM-*-x86_64-*-Hourly2-GP3"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "windows_2022" {
  count       = var.enable_windows_iis ? 1 : 0
  most_recent = true
  owners      = ["801119661308"] # Amazon official Windows

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }
}
