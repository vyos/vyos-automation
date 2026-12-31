# The VyOS zone-based firewall is the policy point. NSGs only add a coarse outer layer:
# - untrust: only what VyOS expects from the internet
# - trust / dmz-nva: permissive, because traffic to any destination must reach the VyOS NICs
# - spoke / dmz workloads: Azure defaults plus what arrives through VyOS

# --------------------------- Untrust (VyOS eth0) --------------------------

resource "azurerm_network_security_group" "untrust" {
  name                = "${var.prefix}-untrust-nsg"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_network_security_rule" "untrust_inbound" {
  for_each = local.untrust_nsg_rules

  name                        = each.key
  priority                    = each.value.priority
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = each.value.protocol
  source_port_range           = "*"
  destination_port_range      = each.value.port
  source_address_prefix       = each.value.source
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group
  network_security_group_name = azurerm_network_security_group.untrust.name
}

resource "azurerm_subnet_network_security_group_association" "untrust" {
  subnet_id                 = azurerm_subnet.untrust.id
  network_security_group_id = azurerm_network_security_group.untrust.id
}

# --------------------------- Trust and DMZ-NVA (VyOS eth1 / eth2) ---------

resource "azurerm_network_security_group" "nva_internal" {
  name                = "${var.prefix}-nva-internal-nsg"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_network_security_rule" "nva_internal_in" {
  name                        = "AllowAllInbound"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group
  network_security_group_name = azurerm_network_security_group.nva_internal.name
}

resource "azurerm_network_security_rule" "nva_internal_out" {
  name                        = "AllowAllOutbound"
  priority                    = 100
  direction                   = "Outbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "*"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group
  network_security_group_name = azurerm_network_security_group.nva_internal.name
}

resource "azurerm_subnet_network_security_group_association" "trust" {
  subnet_id                 = azurerm_subnet.trust.id
  network_security_group_id = azurerm_network_security_group.nva_internal.id
}

resource "azurerm_subnet_network_security_group_association" "dmz_nva" {
  subnet_id                 = azurerm_subnet.dmz_nva.id
  network_security_group_id = azurerm_network_security_group.nva_internal.id
}

# --------------------------- Spoke workloads ------------------------------

resource "azurerm_network_security_group" "spoke" {
  name                = "${var.prefix}-spoke-nsg"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_network_security_rule" "spoke_from_on_prem" {
  for_each = local.spoke_nsg_rules

  name                        = "${each.key}-In"
  priority                    = each.value.priority
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = each.value.cidr
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group
  network_security_group_name = azurerm_network_security_group.spoke.name
}

resource "azurerm_network_security_rule" "spoke_to_on_prem" {
  for_each = local.spoke_nsg_rules

  name                        = "${each.key}-Out"
  priority                    = each.value.priority
  direction                   = "Outbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "*"
  destination_address_prefix  = each.value.cidr
  resource_group_name         = var.resource_group
  network_security_group_name = azurerm_network_security_group.spoke.name
}

resource "azurerm_subnet_network_security_group_association" "spoke" {
  subnet_id                 = azurerm_subnet.spoke_workload.id
  network_security_group_id = azurerm_network_security_group.spoke.id
}

# --------------------------- DMZ workloads --------------------------------
# Inbound web traffic arrives source-NATed to the VyOS DMZ IP, so the Azure
# default rule AllowVnetInBound already covers it.

resource "azurerm_network_security_group" "dmz" {
  name                = "${var.prefix}-dmz-nsg"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_subnet_network_security_group_association" "dmz" {
  subnet_id                 = azurerm_subnet.dmz_workload.id
  network_security_group_id = azurerm_network_security_group.dmz.id
}
