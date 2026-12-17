output "azure_vm_public_ip" {
  value = azurerm_public_ip.vm.ip_address
}

output "azure_web_app" {
  value = var.enable_azure_app_service ? azurerm_linux_web_app.billing_app[0].name : "disabled"
}

output "ssh_command" {
  value = "ssh -i .lab-secrets/karon-lab-azure.pem azureuser@${azurerm_public_ip.vm.ip_address}"
}
