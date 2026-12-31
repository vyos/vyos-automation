output "admin_username" {
  description = "Administrator user name for all VMs."
  value       = var.admin_username
}

output "vyos_public_ips" {
  description = "VyOS public IPs (outbound SNAT, IPsec peers for the on-prem VyOS)."
  value       = { for k, v in azurerm_public_ip.vyos : "vyos-${k}" => v.ip_address }
}

output "web_url" {
  description = "Public load balancer frontend: published DMZ web server (HTTP)."
  value       = "http://${azurerm_public_ip.plb.ip_address}"
}

output "internal_lb_ips" {
  description = "Internal load balancer frontends used as UDR next hops."
  value       = { trust = local.ilb_trust_ip, dmz = local.ilb_dmz_ip }
}

output "spoke_vm_private_ip" {
  description = "Private IP of the spoke test VM."
  value       = var.deploy_test_vms ? azurerm_network_interface.spoke_vm[0].private_ip_address : null
}

output "dmz_web_private_ip" {
  description = "Private IP of the DMZ web server (DNAT target)."
  value       = local.dmz_server_ip
}

output "ssh_allowed_from" {
  description = "Source CIDR allowed to SSH into VyOS. Re-run terraform apply if your public IP changes."
  value       = local.ssh_source_cidr
}

output "ssh_commands" {
  description = "SSH commands. The test VMs are reached through VyOS 01 as a jump host."
  value = {
    vyos_01  = "ssh ${var.admin_username}@${azurerm_public_ip.vyos["01"].ip_address}"
    vyos_02  = "ssh ${var.admin_username}@${azurerm_public_ip.vyos["02"].ip_address}"
    spoke_vm = var.deploy_test_vms ? "ssh -J ${var.admin_username}@${azurerm_public_ip.vyos["01"].ip_address} ${var.admin_username}@${azurerm_network_interface.spoke_vm[0].private_ip_address}" : null
    dmz_web  = var.deploy_test_vms ? "ssh -J ${var.admin_username}@${azurerm_public_ip.vyos["01"].ip_address} ${var.admin_username}@${local.dmz_server_ip}" : null
  }
}
