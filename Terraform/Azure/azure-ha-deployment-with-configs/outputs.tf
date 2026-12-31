output "admin_username" {
  description = "Administrator user name for all VMs."
  value       = var.admin_username
}

output "vyos_01_public_ip" {
  description = "Public IP of VyOS 01 (remote-address of the first tunnel on the on-prem VyOS)."
  value       = azurerm_public_ip.vyos_01_vm_public_ip.ip_address
}

output "vyos_02_public_ip" {
  description = "Public IP of VyOS 02 (remote-address of the second tunnel on the on-prem VyOS)."
  value       = azurerm_public_ip.vyos_02_vm_public_ip.ip_address
}

output "ubuntu_vm_public_ip" {
  description = "Public IP of the Ubuntu test VM in the data VNet."
  value       = azurerm_public_ip.ubuntu_vm_public_ip.ip_address
}

output "ubuntu_vm_private_ip" {
  description = "Private IP of the Ubuntu test VM (ping it from the on-prem LAN)."
  value       = azurerm_network_interface.ubuntu_vm_pub_nic.private_ip_address
}

output "route_server_ips" {
  description = "Azure Route Server BGP peer IPs."
  value       = local.route_server_ips
}

output "route_server_asn" {
  description = "Azure Route Server ASN."
  value       = local.route_server_asn
}

output "ssh_allowed_from" {
  description = "Source CIDR allowed to SSH. Re-run terraform apply if your public IP changes."
  value       = local.ssh_source_cidr
}

output "ssh_command_vyos_01" {
  description = "SSH command for VyOS 01."
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.vyos_01_vm_public_ip.ip_address}"
}

output "ssh_command_vyos_02" {
  description = "SSH command for VyOS 02."
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.vyos_02_vm_public_ip.ip_address}"
}

output "ssh_command_ubuntu_vm" {
  description = "SSH command for the Ubuntu test VM."
  value       = "ssh ${var.admin_username}@${azurerm_public_ip.ubuntu_vm_public_ip.ip_address}"
}
