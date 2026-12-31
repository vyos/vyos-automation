# --------------------------- VyOS public IPs (outbound SNAT + IPsec) -----

resource "azurerm_public_ip" "vyos" {
  for_each = local.vyos

  name                    = "${var.prefix}-vyos-${each.key}-pip"
  location                = var.location
  resource_group_name     = var.resource_group
  allocation_method       = "Static"
  sku                     = "Standard"
  idle_timeout_in_minutes = 30
  tags                    = var.tags
}

# --------------------------- VyOS NICs ------------------------------------
# eth0 untrust (INTERNET zone), eth1 trust (INTERNAL zone), eth2 dmz (DMZ zone)

resource "azurerm_network_interface" "untrust" {
  for_each = local.vyos

  name                           = "${var.prefix}-vyos-${each.key}-untrust-nic"
  location                       = var.location
  resource_group_name            = var.resource_group
  accelerated_networking_enabled = true
  tags                           = var.tags

  ip_configuration {
    name                          = "untrust"
    subnet_id                     = azurerm_subnet.untrust.id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.untrust_ip
    public_ip_address_id          = azurerm_public_ip.vyos[each.key].id
  }
}

resource "azurerm_network_interface" "trust" {
  for_each = local.vyos

  name                           = "${var.prefix}-vyos-${each.key}-trust-nic"
  location                       = var.location
  resource_group_name            = var.resource_group
  ip_forwarding_enabled          = true
  accelerated_networking_enabled = true
  tags                           = var.tags

  ip_configuration {
    name                          = "trust"
    subnet_id                     = azurerm_subnet.trust.id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.trust_ip
  }
}

resource "azurerm_network_interface" "dmz" {
  for_each = local.vyos

  name                           = "${var.prefix}-vyos-${each.key}-dmz-nic"
  location                       = var.location
  resource_group_name            = var.resource_group
  ip_forwarding_enabled          = true
  accelerated_networking_enabled = true
  tags                           = var.tags

  ip_configuration {
    name                          = "dmz"
    subnet_id                     = azurerm_subnet.dmz_nva.id
    private_ip_address_allocation = "Static"
    private_ip_address            = each.value.dmz_ip
  }
}

# --------------------------- VyOS VMs -------------------------------------

resource "azurerm_linux_virtual_machine" "vyos" {
  for_each = local.vyos

  name                = "${var.prefix}-vyos-${each.key}"
  computer_name       = "${var.prefix}-vyos-${each.key}"
  location            = var.location
  resource_group_name = var.resource_group
  size                = var.vyos_vm_size
  zone                = each.value.zone
  tags                = var.tags

  network_interface_ids = [
    azurerm_network_interface.untrust[each.key].id, # eth0 (primary)
    azurerm_network_interface.trust[each.key].id,   # eth1
    azurerm_network_interface.dmz[each.key].id,     # eth2
  ]

  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false

  # Accept the Marketplace terms once per subscription:
  #   az vm image terms accept --publisher sentriumsl --offer vyos-1-2-lts-on-azure --plan vyos-1-3
  
  plan {
    publisher = var.image_publisher
    product   = var.image_offer
    name      = var.image_sku
  }

  source_image_reference {
    publisher = var.image_publisher
    offer     = var.image_offer
    sku       = var.image_sku
    version   = var.image_version
  }

  os_disk {
    name                 = "${var.prefix}-vyos-${each.key}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  boot_diagnostics {}

  custom_data = base64encode(templatefile("${path.module}/files/vyos_user_data.tpl", {
    hostname              = "VyOS-${each.key}"
    ipsec_id              = each.value.ipsec_id
    trust_ip              = each.value.trust_ip
    trust_len             = split("/", var.hub_trust_subnet_prefix)[1]
    trust_gw              = local.trust_gw
    dmz_ip                = each.value.dmz_ip
    dmz_len               = split("/", var.hub_dmz_nva_subnet_prefix)[1]
    dmz_gw                = local.dmz_gw
    spoke_prefix          = var.spoke_vnet_prefix
    dmz_workload_prefix   = var.hub_dmz_workload_subnet_prefix
    dmz_server_ip         = local.dmz_server_ip
    vti_local             = each.value.vti_local
    vti_peer              = each.value.vti_peer
    vyos_bgp_as_number    = var.vyos_bgp_as_number
    on_prem_bgp_as_number = var.on_prem_bgp_as_number
    on_prem_ipsec_id      = var.on_prem_ipsec_id
    ipsec_psk             = var.ipsec_psk
    ssh_source_cidr       = local.ssh_source_cidr
    vyos_pub_nic_ip       = each.value.untrust_ip
  }))
}
