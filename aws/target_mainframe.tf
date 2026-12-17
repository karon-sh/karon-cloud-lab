# Target 6: Real IBM Z (s390x) Compiled GnuCOBOL ELF + IBM z/OSMF REST API Mainframe Lab
# Runs a real linux/s390x container via QEMU binfmt on a $0.02/hr t3.small EC2:
#   1. Real s390x compiled GnuCOBOL ELF (ledger-daemon -> libcob.so.4) crawled by karon-agent-linux-s390x
#   2. Emulated IBM z/OS 2.4 LPAR (LPAR-EMU-Z15.lab.internal: CICS 5.5, Enterprise COBOL 6.2, Db2 12.1, MQ 9.3, Liberty) via z/OSMF REST API
resource "aws_instance" "target_mainframe" {
  count                       = var.enable_mainframe ? 1 : 0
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

  user_data = templatefile("${path.module}/cloud-init/target-mainframe.sh.tftpl", {
    karon_server_url = "http://${aws_instance.karon_server.private_ip}:8080"
    karon_api_key    = random_password.karon_api_key.result
    karon_version    = var.karon_version
  })

  tags = { Name = "karon-lab-ibm-z-mainframe" }
}
