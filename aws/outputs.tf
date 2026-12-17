output "karon_console_url" {
  description = "Live Karon Console URL (locked to your public IP/32)"
  value       = "http://${aws_instance.karon_server.public_ip}:8080/app"
}

output "karon_server_url" {
  description = "Public Karon server base URL (for cross-cloud GCP agents)"
  value       = "http://${aws_instance.karon_server.public_ip}:8080"
}

output "karon_api_key" {
  description = "Bearer API key for agent ingestion"
  value       = random_password.karon_api_key.result
  sensitive   = true
}

output "targets" {
  description = "Provisioned real cloud target hosts"
  value = {
    karon_server   = aws_instance.karon_server.public_ip
    ubuntu_2404    = aws_instance.target_ubuntu.public_ip
    al2023_jvm     = aws_instance.target_al2023.public_ip
    rhel9_selinux  = var.enable_rhel_target ? aws_instance.target_rhel9[0].public_ip : "disabled"
    k3s_cluster    = var.enable_k3s ? aws_instance.target_k3s[0].public_ip : "disabled"
    windows_iis    = var.enable_windows_iis ? aws_instance.target_windows_iis[0].public_ip : "disabled"
    mainframe_z    = var.enable_mainframe ? aws_instance.target_mainframe[0].public_ip : "disabled"
    polyglot_top10 = var.enable_polyglot ? aws_instance.target_polyglot[0].public_ip : "disabled"
    lambdas        = var.enable_aws_lambda ? [aws_lambda_function.orders_node[0].function_name, aws_lambda_function.billing_python[0].function_name] : []
  }
}

output "ssh_commands" {
  description = "Quick SSH debug commands for each Linux host"
  value = {
    karon_server = "ssh -i .lab-secrets/karon-lab-aws.pem ubuntu@${aws_instance.karon_server.public_ip}"
    ubuntu_2404  = "ssh -i .lab-secrets/karon-lab-aws.pem ubuntu@${aws_instance.target_ubuntu.public_ip}"
    al2023_jvm   = "ssh -i .lab-secrets/karon-lab-aws.pem ec2-user@${aws_instance.target_al2023.public_ip}"
    rhel9        = var.enable_rhel_target ? "ssh -i .lab-secrets/karon-lab-aws.pem ec2-user@${aws_instance.target_rhel9[0].public_ip}" : "disabled"
    k3s_cluster  = var.enable_k3s ? "ssh -i .lab-secrets/karon-lab-aws.pem ubuntu@${aws_instance.target_k3s[0].public_ip}" : "disabled"
    mainframe_z  = var.enable_mainframe ? "ssh -i .lab-secrets/karon-lab-aws.pem ubuntu@${aws_instance.target_mainframe[0].public_ip}" : "disabled"
    polyglot     = var.enable_polyglot ? "ssh -i .lab-secrets/karon-lab-aws.pem ubuntu@${aws_instance.target_polyglot[0].public_ip}" : "disabled"
  }
}
