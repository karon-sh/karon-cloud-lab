# Windows AMIs require RSA key pairs (AWS rejects ED25519 for Windows password encryption)
resource "tls_private_key" "lab_win" {
  count     = var.enable_windows_iis ? 1 : 0
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "local_sensitive_file" "ssh_key_win" {
  count           = var.enable_windows_iis ? 1 : 0
  content         = tls_private_key.lab_win[0].private_key_pem
  filename        = "${path.module}/../.lab-secrets/karon-lab-aws-win-rsa.pem"
  file_permission = "0600"
}

resource "aws_key_pair" "lab_win" {
  count      = var.enable_windows_iis ? 1 : 0
  key_name   = "karon-cloud-lab-win-${random_id.suffix.hex}"
  public_key = tls_private_key.lab_win[0].public_key_openssh
}

# Target 5: Real Windows Server 2022 + IIS + .NET site bootstrapped via https://karon.sh/install.ps1
resource "aws_instance" "target_windows_iis" {
  count                       = var.enable_windows_iis ? 1 : 0
  ami                         = data.aws_ami.windows_2022[0].id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.targets.id]
  key_name                    = aws_key_pair.lab_win[0].key_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = 35
    volume_type = "gp3"
  }

  user_data = templatefile("${path.module}/cloud-init/target-windows-iis.ps1.tftpl", {
    karon_server_url = "http://${aws_instance.karon_server.private_ip}:8080"
    karon_api_key    = random_password.karon_api_key.result
    karon_version    = var.karon_version
  })

  tags = { Name = "karon-lab-win2022-iis" }
}
