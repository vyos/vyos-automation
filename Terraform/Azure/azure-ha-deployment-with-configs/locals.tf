# Computed values: naming, access rules, VyOS template inputs.

locals {
  # Resource names (prefix-based, so several deployments can share a resource group)
  name = {
    transit_vnet     = "${var.prefix}-transit-vnet"
    data_vnet        = "${var.prefix}-data-vnet"
    transit_pub_01   = "${var.prefix}-transit-pub-01"
    transit_pub_02   = "${var.prefix}-transit-pub-02"
    transit_priv_01  = "${var.prefix}-transit-priv-01"
    transit_priv_02  = "${var.prefix}-transit-priv-02"
    data_pub         = "${var.prefix}-data-pub"
    public_nsg       = "${var.prefix}-public-nsg"
    private_nsg      = "${var.prefix}-private-nsg"
    data_nsg         = "${var.prefix}-data-nsg"
    route_server     = "${var.prefix}-route-server"
    route_server_pip = "${var.prefix}-route-server-pip"
    vyos_01          = "${var.prefix}-vyos-01"
    vyos_02          = "${var.prefix}-vyos-02"
    test_vm          = "${var.prefix}-ubuntu"
  }

  # SSH source: user-provided CIDR, or the auto-detected public IP of the caller.
  ssh_source_cidr = coalesce(
    var.ssh_allowed_cidr,
    try("${chomp(data.http.my_public_ip[0].response_body)}/32", null)
  )

  # Availability zones for VyOS 01 / 02 (null = no zone, for regions without zones)
  vyos_01_zone = length(var.vyos_zones) > 0 ? var.vyos_zones[0] : null
  vyos_02_zone = length(var.vyos_zones) > 0 ? var.vyos_zones[1] : null

  # Route Server BGP peer IPs and ASN
  route_server_ips = sort(tolist(azurerm_route_server.azure_rs.virtual_router_ips))
  route_server_asn = azurerm_route_server.azure_rs.virtual_router_asn

  # Inputs shared by both VyOS cloud-init templates
  vyos_common_vars = {
    dns                   = var.dns
    ipsec_psk             = var.ipsec_psk
    on_prem_ipsec_id      = var.on_prem_ipsec_id
    vyos_bgp_as_number    = var.vyos_bgp_as_number
    on_prem_bgp_as_number = var.on_prem_bgp_as_number
    data_vnet_prefix      = var.data_vnet_prefix
    route_server_subnet   = var.route_server_subnet_prefix
    route_server_ip_01    = local.route_server_ips[0]
    route_server_ip_02    = local.route_server_ips[1]
    route_server_asn      = local.route_server_asn
  }

  # Inbound rules for the transit public subnets (VyOS WAN NICs)
  public_nsg_rules = {
    SSH           = { priority = 101, protocol = "Tcp", port = "22", source = local.ssh_source_cidr }
    IKE           = { priority = 102, protocol = "Udp", port = "500", source = var.ipsec_allowed_cidr }
    NAT_Traversal = { priority = 103, protocol = "Udp", port = "4500", source = var.ipsec_allowed_cidr }
    ESP           = { priority = 104, protocol = "Esp", port = "*", source = var.ipsec_allowed_cidr }
    ICMP          = { priority = 105, protocol = "Icmp", port = "*", source = "*" }
  }

  # Inbound rules for the data VNet test subnet
  data_nsg_rules = {
    SSH  = { priority = 101, protocol = "Tcp", port = "22", source = local.ssh_source_cidr }
    ICMP = { priority = 102, protocol = "Icmp", port = "*", source = "*" }
  }
}
