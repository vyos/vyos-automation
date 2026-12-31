# --------------------------- Hub VNet -------------------------------------

resource "azurerm_virtual_network" "hub" {
  name                = "${var.prefix}-hub-vnet"
  address_space       = [var.hub_vnet_prefix]
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_subnet" "untrust" {
  name                 = "${var.prefix}-untrust"
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.hub_untrust_subnet_prefix]
}

resource "azurerm_subnet" "trust" {
  name                 = "${var.prefix}-trust"
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.hub_trust_subnet_prefix]
}

resource "azurerm_subnet" "dmz_nva" {
  name                 = "${var.prefix}-dmz-nva"
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.hub_dmz_nva_subnet_prefix]
}

resource "azurerm_subnet" "dmz_workload" {
  name                 = "${var.prefix}-dmz-workload"
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [var.hub_dmz_workload_subnet_prefix]
}

# --------------------------- Spoke VNet -----------------------------------

resource "azurerm_virtual_network" "spoke" {
  name                = "${var.prefix}-spoke-vnet"
  address_space       = [var.spoke_vnet_prefix]
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_subnet" "spoke_workload" {
  name                 = "${var.prefix}-spoke-workload"
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = [var.spoke_workload_subnet_prefix]
}

# --------------------------- Peering --------------------------------------

resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                         = "hub-to-spoke"
  resource_group_name          = var.resource_group
  virtual_network_name         = azurerm_virtual_network.hub.name
  remote_virtual_network_id    = azurerm_virtual_network.spoke.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                         = "spoke-to-hub"
  resource_group_name          = var.resource_group
  virtual_network_name         = azurerm_virtual_network.spoke.name
  remote_virtual_network_id    = azurerm_virtual_network.hub.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
}

# --------------------------- Route tables (UDRs) --------------------------
# Spoke: everything (internet, on-prem, DMZ) goes to the trust internal load balancer.

resource "azurerm_route_table" "spoke" {
  name                = "${var.prefix}-spoke-rt"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_route" "spoke_default" {
  name                   = "default-via-vyos"
  resource_group_name    = var.resource_group
  route_table_name       = azurerm_route_table.spoke.name
  address_prefix         = "0.0.0.0/0"
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = local.ilb_trust_ip
}

# More specific than the peering route to the hub, so spoke -> DMZ is inspected by VyOS.
resource "azurerm_route" "spoke_to_dmz" {
  name                   = "dmz-via-vyos"
  resource_group_name    = var.resource_group
  route_table_name       = azurerm_route_table.spoke.name
  address_prefix         = var.hub_dmz_workload_subnet_prefix
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = local.ilb_trust_ip
}

resource "azurerm_subnet_route_table_association" "spoke" {
  subnet_id      = azurerm_subnet.spoke_workload.id
  route_table_id = azurerm_route_table.spoke.id
}

# DMZ workload: everything goes to the DMZ internal load balancer (traffic enters VyOS on eth2 = DMZ zone).

resource "azurerm_route_table" "dmz" {
  name                = "${var.prefix}-dmz-rt"
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_route" "dmz_default" {
  name                   = "default-via-vyos"
  resource_group_name    = var.resource_group
  route_table_name       = azurerm_route_table.dmz.name
  address_prefix         = "0.0.0.0/0"
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = local.ilb_dmz_ip
}

resource "azurerm_route" "dmz_to_spoke" {
  name                   = "spoke-via-vyos"
  resource_group_name    = var.resource_group
  route_table_name       = azurerm_route_table.dmz.name
  address_prefix         = var.spoke_vnet_prefix
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = local.ilb_dmz_ip
}

resource "azurerm_subnet_route_table_association" "dmz" {
  subnet_id      = azurerm_subnet.dmz_workload.id
  route_table_id = azurerm_route_table.dmz.id
}
