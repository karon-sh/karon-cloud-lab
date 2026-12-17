# Central Karon Server (Ubuntu 24.04 + Docker + Postgres 16 + ghcr.io/karon-sh/karon-server + Grype)
# Also hosts a real Postgres database (`ordersdb`) that target EC2 workloads connect to over TCP
# so Karon discovers live cross-host attack paths!
resource "aws_instance" "karon_server" {
  ami                         = data.aws_ami.ubuntu_2404.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.karon_server.id]
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = true
  iam_instance_profile        = var.enable_aws_lambda ? aws_iam_instance_profile.lambda_collector[0].name : null

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = templatefile("${path.module}/cloud-init/karon-server.sh.tftpl", {
    karon_version     = var.karon_version
    karon_image_tag   = trimprefix(var.karon_version, "v")
    karon_api_key     = random_password.karon_api_key.result
    postgres_password = random_password.postgres_password.result
    aws_region        = var.aws_region
    enable_aws_lambda = var.enable_aws_lambda
  })

  tags = { Name = "karon-lab-server" }
}
