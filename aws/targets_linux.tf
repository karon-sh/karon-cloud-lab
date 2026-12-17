# Target 1: Ubuntu 24.04 — Node.js + Python (real vulnerable manifests) + Nginx HTTPS (10-day expiring TLS cert) + live TCP to Postgres
resource "aws_instance" "target_ubuntu" {
  ami                         = data.aws_ami.ubuntu_2404.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.targets.id]
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/cloud-init/target-ubuntu.sh.tftpl", {
    karon_server_url  = "http://${aws_instance.karon_server.private_ip}:8080"
    karon_api_key     = random_password.karon_api_key.result
    karon_version     = var.karon_version
    postgres_host     = aws_instance.karon_server.private_ip
    postgres_password = random_password.postgres_password.result
  })

  tags = { Name = "karon-lab-ubuntu-checkout" }
}

# Target 2: Amazon Linux 2023 (RPM) — Java OpenJDK + pom.xml (log4j-core 2.14.1 CISA KEV!) + Go HTTP service
resource "aws_instance" "target_al2023" {
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.targets.id]
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/cloud-init/target-al2023.sh.tftpl", {
    karon_server_url = "http://${aws_instance.karon_server.private_ip}:8080"
    karon_api_key    = random_password.karon_api_key.result
    karon_version    = var.karon_version
    upstream_host    = aws_instance.target_ubuntu.private_ip
  })

  tags = { Name = "karon-lab-al2023-payments-jvm" }
}

# Target 3: Red Hat Enterprise Linux 9 (SELinux Enforcing! + RPM + RHEL EOL check)
resource "aws_instance" "target_rhel9" {
  count                       = var.enable_rhel_target ? 1 : 0
  ami                         = data.aws_ami.rhel_9[0].id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.targets.id]
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = true

  user_data = templatefile("${path.module}/cloud-init/target-rhel9.sh.tftpl", {
    karon_server_url = "http://${aws_instance.karon_server.private_ip}:8080"
    karon_api_key    = random_password.karon_api_key.result
    karon_version    = var.karon_version
    postgres_host    = aws_instance.karon_server.private_ip
  })

  tags = { Name = "karon-lab-rhel9-core-erp" }
}
