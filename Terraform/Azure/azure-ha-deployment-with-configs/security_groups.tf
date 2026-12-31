# --------------------------- Transit public subnets (VyOS WAN) ------------

resource "azurerm_network_security_group" "public_nsg" {
  name                = local.name.public_nsg
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_network_security_rule" "public_inbound" {
  for_each = local.public_nsg_rules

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
  network_security_group_name = azurerm_network_security_group.public_nsg.name
}

# --------------------------- Transit private subnets (VyOS LAN) -----------
# Traffic from the VNets, peered VNets and routes learned via Route Server
# (VirtualNetwork service tag). Includes the BGP sessions with Route Server.

resource "azurerm_network_security_group" "private_nsg" {
  name                = local.name.private_nsg
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_network_security_rule" "private_from_vnet" {
  name                        = "AllowVirtualNetworkInbound"
  priority                    = 100
  direction                   = "Inbound"
  access                      = "Allow"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "VirtualNetwork"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group
  network_security_group_name = azurerm_network_security_group.private_nsg.name
}

# --------------------------- Data VNet subnet (test VM) -------------------

resource "azurerm_network_security_group" "data_nsg" {
  name                = local.name.data_nsg
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_network_security_rule" "data_inbound" {
  for_each = local.data_nsg_rules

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
  network_security_group_name = azurerm_network_security_group.data_nsg.name
}
