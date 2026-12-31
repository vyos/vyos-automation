# ======================= Public load balancer (inbound web to DMZ) =======
# Frontend public IP -> VyOS eth0 (TCP 80/443). VyOS DNATs to the DMZ web server.

resource "azurerm_public_ip" "plb" {
  name                = "${var.prefix}-plb-pip"
  location            = var.location
  resource_group_name = var.resource_group
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_lb" "public" {
  name                = "${var.prefix}-plb"
  location            = var.location
  resource_group_name = var.resource_group
  sku                 = "Standard"
  tags                = var.tags

  frontend_ip_configuration {
    name                 = "web"
    public_ip_address_id = azurerm_public_ip.plb.id
  }
}

resource "azurerm_lb_backend_address_pool" "public" {
  name            = "vyos-untrust"
  loadbalancer_id = azurerm_lb.public.id
}

resource "azurerm_lb_probe" "public" {
  name                = "vyos-ssh"
  loadbalancer_id     = azurerm_lb.public.id
  protocol            = "Tcp"
  port                = 22
  interval_in_seconds = 5
}

resource "azurerm_lb_rule" "public" {
  for_each = toset(["80", "443"])

  name                           = "tcp-${each.value}"
  loadbalancer_id                = azurerm_lb.public.id
  protocol                       = "Tcp"
  frontend_port                  = tonumber(each.value)
  backend_port                   = tonumber(each.value)
  frontend_ip_configuration_name = "web"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.public.id]
  probe_id                       = azurerm_lb_probe.public.id
  disable_outbound_snat          = true # VyOS uses its own public IP for outbound
  floating_ip_enabled            = false
}

# ======================= Internal load balancer: trust (spokes) ==========
# UDR next hop for the spokes. HA ports = all protocols, all ports.

resource "azurerm_lb" "trust" {
  name                = "${var.prefix}-ilb-trust"
  location            = var.location
  resource_group_name = var.resource_group
  sku                 = "Standard"
  tags                = var.tags

  frontend_ip_configuration {
    name                          = "trust"
    subnet_id                     = azurerm_subnet.trust.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.ilb_trust_ip
  }
}

resource "azurerm_lb_backend_address_pool" "trust" {
  name            = "vyos-trust"
  loadbalancer_id = azurerm_lb.trust.id
}

resource "azurerm_lb_probe" "trust" {
  name                = "vyos-ssh"
  loadbalancer_id     = azurerm_lb.trust.id
  protocol            = "Tcp"
  port                = 22
  interval_in_seconds = 5
}

resource "azurerm_lb_rule" "trust_ha_ports" {
  name                           = "ha-ports"
  loadbalancer_id                = azurerm_lb.trust.id
  protocol                       = "All"
  frontend_port                  = 0
  backend_port                   = 0
  frontend_ip_configuration_name = "trust"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.trust.id]
  probe_id                       = azurerm_lb_probe.trust.id
  floating_ip_enabled            = false
}

# ======================= Internal load balancer: DMZ =====================
# UDR next hop for the DMZ workload subnet, so DMZ traffic enters VyOS on eth2.

resource "azurerm_lb" "dmz" {
  name                = "${var.prefix}-ilb-dmz"
  location            = var.location
  resource_group_name = var.resource_group
  sku                 = "Standard"
  tags                = var.tags

  frontend_ip_configuration {
    name                          = "dmz"
    subnet_id                     = azurerm_subnet.dmz_nva.id
    private_ip_address_allocation = "Static"
    private_ip_address            = local.ilb_dmz_ip
  }
}

resource "azurerm_lb_backend_address_pool" "dmz" {
  name            = "vyos-dmz"
  loadbalancer_id = azurerm_lb.dmz.id
}

resource "azurerm_lb_probe" "dmz" {
  name                = "vyos-ssh"
  loadbalancer_id     = azurerm_lb.dmz.id
  protocol            = "Tcp"
  port                = 22
  interval_in_seconds = 5
}

resource "azurerm_lb_rule" "dmz_ha_ports" {
  name                           = "ha-ports"
  loadbalancer_id                = azurerm_lb.dmz.id
  protocol                       = "All"
  frontend_port                  = 0
  backend_port                   = 0
  frontend_ip_configuration_name = "dmz"
  backend_address_pool_ids       = [azurerm_lb_backend_address_pool.dmz.id]
  probe_id                       = azurerm_lb_probe.dmz.id
  floating_ip_enabled            = false
}

# ======================= Backend pool membership =========================

resource "azurerm_network_interface_backend_address_pool_association" "public" {
  for_each = local.vyos

  network_interface_id    = azurerm_network_interface.untrust[each.key].id
  ip_configuration_name   = "untrust"
  backend_address_pool_id = azurerm_lb_backend_address_pool.public.id
}

resource "azurerm_network_interface_backend_address_pool_association" "trust" {
  for_each = local.vyos

  network_interface_id    = azurerm_network_interface.trust[each.key].id
  ip_configuration_name   = "trust"
  backend_address_pool_id = azurerm_lb_backend_address_pool.trust.id
}

resource "azurerm_network_interface_backend_address_pool_association" "dmz" {
  for_each = local.vyos

  network_interface_id    = azurerm_network_interface.dmz[each.key].id
  ip_configuration_name   = "dmz"
  backend_address_pool_id = azurerm_lb_backend_address_pool.dmz.id
}
