# --------------------------- VyOS 01 --------------------------------------

resource "azurerm_linux_virtual_machine" "net_01_VyOS_01" {
  name                = local.vyos_01_name
  computer_name       = local.vyos_01_name
  location            = var.location
  resource_group_name = var.resource_group
  size                = var.vm_size
  tags                = var.tags

  network_interface_ids = [
    azurerm_network_interface.azure_vnet_01_vyos_01_nic_pub.id, # first NIC = primary (eth0)
    azurerm_network_interface.azure_vnet_01_vyos_01_nic_priv.id,
  ]

  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false


  # Marketplace purchase plan. Accept the terms once per subscription:
  #   az vm image terms accept --publisher sentriumsl --offer vyos-1-2-lts-on-azure --plan vyos-1-3
  
  plan {
    publisher = var.image_publisher    # sentriumsl
    product   = var.image_offer        # vyos-1-2-lts-on-azure 
    name      = var.image_sku          # vyos-1-3   

  }

  source_image_reference {
    publisher = var.image_publisher    # sentriumsl
    offer     = var.image_offer        # vyos-1-2-lts-on-azure
    sku       = var.image_sku          # vyos-1-3
    version   = var.image_version      # 1.5.1 
  } 

  os_disk {
    name                 = join("_", [var.prefix, "VyOS", "01", "osdisk"])
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  # Managed boot diagnostics: enables the serial console for troubleshooting.
  boot_diagnostics {}

  custom_data = base64encode(templatefile("${path.module}/files/vyos_01_user_data.tpl", {
    ipsec_psk                  = var.ipsec_psk
    vnet_01_priv_subnet_prefix = var.vnet_01_priv_subnet_prefix
    public_ip_address_01       = azurerm_public_ip.azure_vnet_01_public_address.ip_address
    on_prem_ipsec_id           = var.on_prem_ipsec_id
    vyos_01_pub_nic_ip         = azurerm_network_interface.azure_vnet_01_vyos_01_nic_pub.private_ip_address
    vyos_01_priv_nic_ip        = azurerm_network_interface.azure_vnet_01_vyos_01_nic_priv.private_ip_address
    dns_1                      = var.dns_1
    dns_2                      = var.dns_2
    vnet_01_bgp_as_number      = var.vnet_01_bgp_as_number
    on_prem_bgp_as_number      = var.on_prem_bgp_as_number
  }))
}
