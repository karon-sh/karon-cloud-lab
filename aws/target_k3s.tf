# Target 4: Real Kubernetes (k3s single-node cluster on Ubuntu 24.04)
# Runs real K8s Deployments (Node.js + Python) + installs Karon's REAL published OCI Helm chart:
#   helm install karon oci://ghcr.io/karon-sh/charts/karon
# Works in ~3 minutes for ~$0.02/hr and runs cleanly even on AWS Free Account Plan!
resource "aws_instance" "target_k3s" {
  count                       = var.enable_k3s ? 1 : 0
  ami                         = data.aws_ami.ubuntu_2404.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.targets.id]
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
  }

  user_data = templatefile("${path.module}/cloud-init/target-k3s.sh.tftpl", {
    karon_server_url = "http://${aws_instance.karon_server.private_ip}:8080"
    karon_api_key    = random_password.karon_api_key.result
    karon_image_tag  = trimprefix(var.karon_version, "v")
    postgres_host    = aws_instance.karon_server.private_ip
  })

  tags = { Name = "karon-lab-k3s-cluster" }
}
