# Optional test VMs. They have no public IP: reach them through a VyOS (SSH jump host)
# or, for the DMZ web server, through the public load balancer.

# --------------------------- Spoke test VM --------------------------------

resource "azurerm_network_interface" "spoke_vm" {
  count = var.deploy_test_vms ? 1 : 0

  name                = "${var.prefix}-spoke-vm-nic"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.spoke_workload.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "spoke_vm" {
  count = var.deploy_test_vms ? 1 : 0

  name                            = "${var.prefix}-spoke-vm"
  location                        = var.location
  resource_group_name             = var.resource_group
  size                            = var.test_vm_size
  network_interface_ids           = [azurerm_network_interface.spoke_vm[0].id]
  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false
  tags                            = var.tags

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  os_disk {
    name                 = "${var.prefix}-spoke-vm-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  boot_diagnostics {}
}

# --------------------------- DMZ web server -------------------------------

resource "azurerm_network_interface" "dmz_web" {
  count = var.deploy_test_vms ? 1 : 0

  name                = "${var.prefix}-dmz-web-nic"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags

  ip_configuration {
    name                          = "dmz"
    subnet_id                     = azurerm_subnet.dmz_workload.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.dmz_server_ip
  }
}

resource "azurerm_linux_virtual_machine" "dmz_web" {
  count = var.deploy_test_vms ? 1 : 0

  name                            = "${var.prefix}-dmz-web"
  location                        = var.location
  resource_group_name             = var.resource_group
  size                            = var.test_vm_size
  network_interface_ids           = [azurerm_network_interface.dmz_web[0].id]
  admin_username                  = var.admin_username
  admin_password                  = var.admin_password
  disable_password_authentication = false
  tags                            = var.tags

  # Installs nginx; retries until VyOS allows outbound HTTP/HTTPS.
  custom_data = filebase64("${path.module}/files/dmz_web_cloud_init.yaml")

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  os_disk {
    name                 = "${var.prefix}-dmz-web-osdisk"
    caching              = "ReadWrite"
    storage_account_type = var.os_disk_type
  }

  boot_diagnostics {}

  depends_on = [azurerm_linux_virtual_machine.vyos, azurerm_subnet_route_table_association.dmz]
}
