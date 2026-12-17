# Target 5: Real Windows Server 2022 + IIS + .NET site bootstrapped via https://karon.sh/install.ps1
resource "aws_instance" "target_windows_iis" {
  count                       = var.enable_windows_iis ? 1 : 0
  ami                         = data.aws_ami.windows_2022[0].id
  instance_type               = "t3.medium"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.targets.id]
  key_name                    = aws_key_pair.lab.key_name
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
