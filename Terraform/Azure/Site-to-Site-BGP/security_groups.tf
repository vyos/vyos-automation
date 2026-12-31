resource "azurerm_network_security_group" "VyOS" {
  name                = join("-", [var.prefix, "VyOS", "SG"])
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

# Inbound rules for the VyOS public NIC (defined in locals.tf).
resource "azurerm_network_security_rule" "vyos_public_inbound" {
  for_each = local.vyos_public_nsg_rules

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
  network_security_group_name = azurerm_network_security_group.VyOS.name
}