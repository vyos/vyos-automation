# --------------------------- Public IPs -----------------------------------

resource "azurerm_public_ip" "vyos_01_vm_public_ip" {
  name                    = "${local.name.vyos_01}-pip"
  location                = var.location
  resource_group_name     = var.resource_group
  allocation_method       = "Static"
  sku                     = "Standard"
  idle_timeout_in_minutes = 30
  tags                    = var.tags
}

resource "azurerm_public_ip" "vyos_02_vm_public_ip" {
  name                    = "${local.name.vyos_02}-pip"
  location                = var.location
  resource_group_name     = var.resource_group
  allocation_method       = "Static"
  sku                     = "Standard"
  idle_timeout_in_minutes = 30
  tags                    = var.tags
}

resource "azurerm_public_ip" "ubuntu_vm_public_ip" {
  name                    = "${local.name.test_vm}-pip"
  location                = var.location
  resource_group_name     = var.resource_group
  allocation_method       = "Static"
  sku                     = "Standard"
  idle_timeout_in_minutes = 30
  tags                    = var.tags
}

# --------------------------- Network interfaces ---------------------------

resource "azurerm_network_interface" "vyos_01_pub_nic" {
  name                           = "${local.name.vyos_01}-pub-nic"
  location                       = var.location
  resource_group_name            = var.resource_group
  accelerated_networking_enabled = true
  tags                           = var.tags

  ip_configuration {
    name                          = "vyos-01-public"
    subnet_id                     = azurerm_subnet.transit_vnet_public_subnet_01.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.vyos_01_public_nic_ip_address
    public_ip_address_id          = azurerm_public_ip.vyos_01_vm_public_ip.id
  }
}

resource "azurerm_network_interface" "vyos_01_priv_nic" {
  name                           = "${local.name.vyos_01}-priv-nic"
  location                       = var.location
  resource_group_name            = var.resource_group
  ip_forwarding_enabled          = true
  accelerated_networking_enabled = true
  tags                           = var.tags

  ip_configuration {
    name                          = "vyos-01-private"
    subnet_id                     = azurerm_subnet.transit_vnet_private_subnet_01.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.vyos_01_priv_nic_ip_address
  }
}

resource "azurerm_network_interface" "vyos_02_pub_nic" {
  name                           = "${local.name.vyos_02}-pub-nic"
  location                       = var.location
  resource_group_name            = var.resource_group
  accelerated_networking_enabled = true
  tags                           = var.tags

  ip_configuration {
    name                          = "vyos-02-public"
    subnet_id                     = azurerm_subnet.transit_vnet_public_subnet_02.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.vyos_02_public_nic_ip_address
    public_ip_address_id          = azurerm_public_ip.vyos_02_vm_public_ip.id
  }
}

resource "azurerm_network_interface" "vyos_02_priv_nic" {
  name                           = "${local.name.vyos_02}-priv-nic"
  location                       = var.location
  resource_group_name            = var.resource_group
  ip_forwarding_enabled          = true
  accelerated_networking_enabled = true
  tags                           = var.tags

  ip_configuration {
    name                          = "vyos-02-private"
    subnet_id                     = azurerm_subnet.transit_vnet_private_subnet_02.id
    private_ip_address_allocation = "Static"
    private_ip_address            = var.vyos_02_priv_nic_ip_address
  }
}

resource "azurerm_network_interface" "ubuntu_vm_pub_nic" {
  name                = "${local.name.test_vm}-nic"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags

  ip_configuration {
    name                          = "ubuntu-public"
    subnet_id                     = azurerm_subnet.data_vnet_public_subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.ubuntu_vm_public_ip.id
  }
}

# --------------------------- VyOS 01 --------------------------------------

resource "azurerm_linux_virtual_machine" "vyos_01_vm" {
  name                = local.name.vyos_01
  computer_name       = local.name.vyos_01
  location            = var.location
  resource_group_name = var.resource_group
  size                = var.vyos_vm_size
  zone                = local.vyos_01_zone
  tags                = var.tags

  network_interface_ids = [
    azurerm_network_interface.vyos_01_pub_nic.id, # first NIC = primary (eth0)
    azurerm_network_interface.vyos_01_priv_nic.id,
  ]

  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false

  # Marketplace purchase plan. Accept the terms once per subscription:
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
    name                 = "${local.name.vyos_01}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  boot_diagnostics {}

  custom_data = base64encode(templatefile("${path.module}/files/vyos_01_user_data.tpl", merge(local.vyos_common_vars, {
    vyos_pub_nic_ip   = azurerm_network_interface.vyos_01_pub_nic.private_ip_address
    vyos_priv_nic_ip  = azurerm_network_interface.vyos_01_priv_nic.private_ip_address
    vyos_priv_subnet  = var.transit_vnet_private_subnet_01_prefix
    vyos_priv_gateway = cidrhost(var.transit_vnet_private_subnet_01_prefix, 1)
  })))

  # The Route Server BGP peerings must exist before VyOS starts BGP.
  depends_on = [azurerm_route_server_bgp_connection.rs_bgp_vyos_01]
}

# --------------------------- VyOS 02 --------------------------------------

resource "azurerm_linux_virtual_machine" "vyos_02_vm" {
  name                = local.name.vyos_02
  computer_name       = local.name.vyos_02
  location            = var.location
  resource_group_name = var.resource_group
  size                = var.vyos_vm_size
  zone                = local.vyos_02_zone
  tags                = var.tags

  network_interface_ids = [
    azurerm_network_interface.vyos_02_pub_nic.id, # first NIC = primary (eth0)
    azurerm_network_interface.vyos_02_priv_nic.id,
  ]

  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false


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
    name                 = "${local.name.vyos_02}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  boot_diagnostics {}

  custom_data = base64encode(templatefile("${path.module}/files/vyos_02_user_data.tpl", merge(local.vyos_common_vars, {
    vyos_pub_nic_ip   = azurerm_network_interface.vyos_02_pub_nic.private_ip_address
    vyos_priv_nic_ip  = azurerm_network_interface.vyos_02_priv_nic.private_ip_address
    vyos_priv_subnet  = var.transit_vnet_private_subnet_02_prefix
    vyos_priv_gateway = cidrhost(var.transit_vnet_private_subnet_02_prefix, 1)
  })))

  depends_on = [azurerm_route_server_bgp_connection.rs_bgp_vyos_02]
}

# --------------------------- Ubuntu test VM (data VNet) -------------------

resource "azurerm_linux_virtual_machine" "ubuntu_vm" {
  name                = local.name.test_vm
  computer_name       = local.name.test_vm
  location            = var.location
  resource_group_name = var.resource_group
  size                = var.ubuntu_vm_size
  tags                = var.tags

  network_interface_ids = [azurerm_network_interface.ubuntu_vm_pub_nic.id]

  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  os_disk {
    name                 = "${local.name.test_vm}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  boot_diagnostics {}
}
