# Computed values: naming, tags, access rules.
# Computed values: naming, tags, access rules.

locals {
  vyos_01_name = join("-", [var.prefix, "VyOS", "01"])

  # SSH source: user-provided CIDR, or the auto-detected public IP of the caller.
  ssh_source_cidr = coalesce(
    var.ssh_allowed_cidr,
    try("${chomp(data.http.my_public_ip[0].response_body)}/24", null)
  )

  # Inbound rules for the VyOS public NIC.
  # # IPsec traffic is accepted from var.ipsec_allowed_cidr (the on-prem VyOS initiates, its IP can be dynamic).
  vyos_public_nsg_rules = {
    SSH           = { priority = 101, protocol = "Tcp", port = "22", source = local.ssh_source_cidr }
    Wireguard     = { priority = 102, protocol = "Udp", port = "51820", source = "*" }
    OpenVPN       = { priority = 103, protocol = "Udp", port = "1194", source = "*" }
    ESP           = { priority = 104, protocol = "Esp", port = "*", source = var.ipsec_allowed_cidr }
    IKE           = { priority = 105, protocol = "Udp", port = "500", source = var.ipsec_allowed_cidr }
    IPSEC         = { priority = 106, protocol = "Udp", port = "1701", source = var.ipsec_allowed_cidr }
    NAT_Traversal = { priority = 107, protocol = "Udp", port = "4500", source = var.ipsec_allowed_cidr }
  }
}