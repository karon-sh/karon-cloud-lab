# Target 7: Full Top-10 Languages + Static SPA/CDN + Datastores + Legacy POSIX Probe Polyglot VM
# Battle-tests EVERY remaining language/runtime claimed in README.md on a single $0.02/hr t3.small:
#   Rust, PHP (Laravel), Ruby (Rails), Elixir/BEAM (Phoenix), C++, Kotlin (Ktor), Scala (Akka),
#   Linux .NET 8, Apache httpd + Static SPA/CDN (jQuery/Angular/Lodash), Redis, PostgreSQL, and karon-legacy-probe.sh
resource "aws_instance" "target_polyglot" {
  count                       = var.enable_polyglot ? 1 : 0
  ami                         = data.aws_ami.ubuntu_2404.id
  instance_type               = "t3.small"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.targets.id]
  key_name                    = aws_key_pair.lab.key_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = 30
    volume_type = "gp3"
  }

  user_data = templatefile("${path.module}/cloud-init/target-polyglot.sh.tftpl", {
    karon_server_url = "http://${aws_instance.karon_server.private_ip}:8080"
    karon_api_key    = random_password.karon_api_key.result
    karon_version    = var.karon_version
    postgres_host    = aws_instance.karon_server.private_ip
  })

  tags = { Name = "karon-lab-polyglot-fleet" }
}
