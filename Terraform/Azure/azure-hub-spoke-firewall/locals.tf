locals {
  ssh_source_cidr = coalesce(
    var.ssh_allowed_cidr,
    try("${chomp(data.http.my_public_ip[0].response_body)}/32", null)
  )

  # Azure subnet gateway = first usable address (.1)
  trust_gw = cidrhost(var.hub_trust_subnet_prefix, 1)
  dmz_gw   = cidrhost(var.hub_dmz_nva_subnet_prefix, 1)

  # Fixed addresses
  ilb_trust_ip  = cidrhost(var.hub_trust_subnet_prefix, 10)
  ilb_dmz_ip    = cidrhost(var.hub_dmz_nva_subnet_prefix, 10)
  dmz_server_ip = cidrhost(var.hub_dmz_workload_subnet_prefix, 10)

  # The two stand-alone VyOS firewalls (active/active behind the load balancers)
  vyos = {
    "01" = {
      zone       = length(var.vyos_zones) > 0 ? var.vyos_zones[0] : null
      untrust_ip = cidrhost(var.hub_untrust_subnet_prefix, 11)
      trust_ip   = cidrhost(var.hub_trust_subnet_prefix, 11)
      dmz_ip     = cidrhost(var.hub_dmz_nva_subnet_prefix, 11)
      vti_local  = "10.2.100.11"
      vti_peer   = "10.1.100.11"
      ipsec_id   = "VyOS_01_Azure"
    }
    "02" = {
      zone       = length(var.vyos_zones) > 0 ? var.vyos_zones[1] : null
      untrust_ip = cidrhost(var.hub_untrust_subnet_prefix, 12)
      trust_ip   = cidrhost(var.hub_trust_subnet_prefix, 12)
      dmz_ip     = cidrhost(var.hub_dmz_nva_subnet_prefix, 12)
      vti_local  = "10.2.100.12"
      vti_peer   = "10.1.100.12"
      ipsec_id   = "VyOS_02_Azure"
    }
  }

  # NSG on the untrust subnet (VyOS eth0)
  untrust_nsg_rules = {
    SSH           = { priority = 101, protocol = "Tcp", port = "22", source = local.ssh_source_cidr }
    IKE           = { priority = 102, protocol = "Udp", port = "500", source = var.ipsec_allowed_cidr }
    NAT_Traversal = { priority = 103, protocol = "Udp", port = "4500", source = var.ipsec_allowed_cidr }
    ESP           = { priority = 104, protocol = "Esp", port = "*", source = var.ipsec_allowed_cidr }
    HTTP          = { priority = 110, protocol = "Tcp", port = "80", source = "Internet" }
    HTTPS         = { priority = 111, protocol = "Tcp", port = "443", source = "Internet" }
  }

  # Spoke workload NSG: also allow the on-prem networks (they reach the spoke through VyOS without NAT)
  spoke_nsg_rules = {
    for idx, cidr in var.on_prem_prefixes : "OnPrem-${idx}" => { priority = 200 + idx, cidr = cidr }
  }
}
