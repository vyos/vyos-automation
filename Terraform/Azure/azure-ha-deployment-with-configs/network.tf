# --------------------------- Virtual networks -----------------------------

resource "azurerm_virtual_network" "transit_vnet" {
  name                = local.name.transit_vnet
  address_space       = [var.transit_vnet_prefix]
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

resource "azurerm_virtual_network" "data_vnet" {
  name                = local.name.data_vnet
  address_space       = [var.data_vnet_prefix]
  location            = var.location
  resource_group_name = var.resource_group
  tags                = var.tags
}

# --------------------------- Subnets --------------------------------------
# The RouteServerSubnet is defined in route_server.tf.

resource "azurerm_subnet" "transit_vnet_public_subnet_01" {
  name                 = local.name.transit_pub_01
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.transit_vnet.name
  address_prefixes     = [var.transit_vnet_public_subnet_01_prefix]
}

resource "azurerm_subnet" "transit_vnet_public_subnet_02" {
  name                 = local.name.transit_pub_02
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.transit_vnet.name
  address_prefixes     = [var.transit_vnet_public_subnet_02_prefix]
}

resource "azurerm_subnet" "transit_vnet_private_subnet_01" {
  name                 = local.name.transit_priv_01
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.transit_vnet.name
  address_prefixes     = [var.transit_vnet_private_subnet_01_prefix]
}

resource "azurerm_subnet" "transit_vnet_private_subnet_02" {
  name                 = local.name.transit_priv_02
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.transit_vnet.name
  address_prefixes     = [var.transit_vnet_private_subnet_02_prefix]
}

resource "azurerm_subnet" "data_vnet_public_subnet" {
  name                 = local.name.data_pub
  resource_group_name  = var.resource_group
  virtual_network_name = azurerm_virtual_network.data_vnet.name
  address_prefixes     = [var.data_vnet_public_subnet_prefix]
}

# --------------------------- NSG associations -----------------------------

resource "azurerm_subnet_network_security_group_association" "transit_vnet_public_subnet_01_association" {
  subnet_id                 = azurerm_subnet.transit_vnet_public_subnet_01.id
  network_security_group_id = azurerm_network_security_group.public_nsg.id
}

resource "azurerm_subnet_network_security_group_association" "transit_vnet_public_subnet_02_association" {
  subnet_id                 = azurerm_subnet.transit_vnet_public_subnet_02.id
  network_security_group_id = azurerm_network_security_group.public_nsg.id
}

resource "azurerm_subnet_network_security_group_association" "transit_vnet_priv_subnet_01_association" {
  subnet_id                 = azurerm_subnet.transit_vnet_private_subnet_01.id
  network_security_group_id = azurerm_network_security_group.private_nsg.id
}

resource "azurerm_subnet_network_security_group_association" "transit_vnet_priv_subnet_02_association" {
  subnet_id                 = azurerm_subnet.transit_vnet_private_subnet_02.id
  network_security_group_id = azurerm_network_security_group.private_nsg.id
}

resource "azurerm_subnet_network_security_group_association" "data_vnet_public_subnet_association" {
  subnet_id                 = azurerm_subnet.data_vnet_public_subnet.id
  network_security_group_id = azurerm_network_security_group.data_nsg.id
}

# --------------------------- VNet peering ---------------------------------
# The data VNet uses the transit VNet's Route Server (use_remote_gateways),
# so routes learned from on-prem are programmed in the data VNet too.

resource "azurerm_virtual_network_peering" "transit_to_data" {
  name                         = "transit-to-data"
  resource_group_name          = var.resource_group
  virtual_network_name         = azurerm_virtual_network.transit_vnet.name
  remote_virtual_network_id    = azurerm_virtual_network.data_vnet.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  allow_gateway_transit        = true

  depends_on = [azurerm_route_server.azure_rs]
}

resource "azurerm_virtual_network_peering" "data_to_transit" {
  name                         = "data-to-transit"
  resource_group_name          = var.resource_group
  virtual_network_name         = azurerm_virtual_network.data_vnet.name
  remote_virtual_network_id    = azurerm_virtual_network.transit_vnet.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  use_remote_gateways          = true

  # use_remote_gateways requires the Route Server to exist in the transit VNet.
  depends_on = [azurerm_route_server.azure_rs, azurerm_virtual_network_peering.transit_to_data]
}
