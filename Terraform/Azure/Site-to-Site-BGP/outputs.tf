# Management information
output "Admin_Username" {
  value = var.admin_username
}

output "VyOS_01_Public_IP_Address" {
  description = "Public IP address of the Azure VyOS (use it as the remote peer on the on-prem VyOS)."
  value       = azurerm_public_ip.azure_vnet_01_public_address.ip_address
}

output "ssh_allowed_from" {
  description = "Source CIDR allowed to SSH into VyOS. Re-run terraform apply if your public IP changes."
  value       = local.ssh_source_cidr
}


output "ssh_command" {
  description = "SSH command for the Azure VyOS."
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.azure_vnet_01_public_address.ip_address}"
}