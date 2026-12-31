# -----------------------------------------------------------------
# General

variable "subscription_id" {
  description = "Azure subscription ID. Leave null to use the ARM_SUBSCRIPTION_ID environment variable."
  type        = string
  default     = null

  validation {
    condition     = var.subscription_id == null || can(regex("^[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "subscription_id must be a subscription GUID."
  }
}

variable "location" {
  description = "Azure region where all resources will be deployed (e.g. westeurope). Use a region with availability zones, or set vyos_zones = []."
  type        = string
}

variable "resource_group" {
  description = "Name of an existing Azure Resource Group."
  type        = string
}

variable "prefix" {
  description = "Prefix for all resource names."
  type        = string
  default     = "vyos-ha"

  validation {
    condition     = can(regex("^[A-Za-z0-9-]{1,30}$", var.prefix))
    error_message = "prefix must be 1-30 characters: letters, digits and hyphens."
  }
}

variable "tags" {
  description = "A map of tags to add to all resources."
  type        = map(string)
  default = {
    environment = "lab"
    project     = "vyos-demo"
    created-by  = "Terraform"
  }
}

variable "dns" {
  description = "DNS server used by VyOS."
  type        = string
  default     = "8.8.8.8"
}

# -----------------------------------------------------------------
# Credentials and access

variable "admin_username" {
  description = "Administrator user name for the VyOS and Ubuntu VMs."
  type        = string
  default     = "adminuser"
}

variable "admin_password" {
  description = "Administrator password for the VMs. Terraform prompts for it, or set TF_VAR_admin_password."
  type        = string
  sensitive   = true

  validation {
    condition = (
      length(var.admin_password) >= 12 && length(var.admin_password) <= 72 &&
      (
        (length(regexall("[a-z]", var.admin_password)) > 0 ? 1 : 0) +
        (length(regexall("[A-Z]", var.admin_password)) > 0 ? 1 : 0) +
        (length(regexall("[0-9]", var.admin_password)) > 0 ? 1 : 0) +
        (length(regexall("[^a-zA-Z0-9]", var.admin_password)) > 0 ? 1 : 0)
      ) >= 3
    )
    error_message = "Password must be 12-72 characters and contain 3 of: lowercase, uppercase, digit, special character."
  }
}

variable "ipsec_psk" {
  description = "IPsec pre-shared key. Must match the on-prem VyOS. Terraform prompts for it, or set TF_VAR_ipsec_psk."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.ipsec_psk) >= 16 && !can(regex("'", var.ipsec_psk))
    error_message = "ipsec_psk must be at least 16 characters and must not contain single quotes."
  }
}

variable "ssh_allowed_cidr" {
  description = "CIDR allowed to SSH into the VMs. Leave null to auto-detect your current public IP."
  type        = string
  default     = null

  validation {
    condition     = var.ssh_allowed_cidr == null || can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "ssh_allowed_cidr must be a valid CIDR, e.g. 203.0.113.10/32."
  }
}

variable "ipsec_allowed_cidr" {
  description = "Source allowed to reach the IPsec ports (IKE, NAT-T, ESP). Use \"*\" for a dynamic on-prem IP, or restrict it, e.g. to your ISP range."
  type        = string
  default     = "*"

  validation {
    condition     = var.ipsec_allowed_cidr == "*" || can(cidrhost(var.ipsec_allowed_cidr, 0))
    error_message = "ipsec_allowed_cidr must be \"*\" or a valid CIDR."
  }
}

# -----------------------------------------------------------------
# Transit VNet (VyOS + Route Server)

variable "transit_vnet_prefix" {
  description = "Address space of the transit VNet."
  type        = string
  default     = "192.168.0.0/19"

  validation {
    condition     = can(cidrhost(var.transit_vnet_prefix, 0))
    error_message = "transit_vnet_prefix must be a valid CIDR."
  }
}

variable "transit_vnet_public_subnet_01_prefix" {
  description = "Public subnet for VyOS 01."
  type        = string
  default     = "192.168.1.0/24"
}

variable "transit_vnet_public_subnet_02_prefix" {
  description = "Public subnet for VyOS 02."
  type        = string
  default     = "192.168.2.0/24"
}

variable "transit_vnet_private_subnet_01_prefix" {
  description = "Private subnet for VyOS 01."
  type        = string
  default     = "192.168.11.0/24"
}

variable "transit_vnet_private_subnet_02_prefix" {
  description = "Private subnet for VyOS 02."
  type        = string
  default     = "192.168.21.0/24"
}

variable "route_server_subnet_prefix" {
  description = "RouteServerSubnet prefix (/27 or larger)."
  type        = string
  default     = "192.168.3.0/27"

  validation {
    condition     = can(cidrhost(var.route_server_subnet_prefix, 0)) && tonumber(split("/", var.route_server_subnet_prefix)[1]) <= 27
    error_message = "route_server_subnet_prefix must be a valid CIDR of /27 or larger."
  }
}

# -----------------------------------------------------------------
# Data VNet (spoke with a test VM)

variable "data_vnet_prefix" {
  description = "Address space of the data (spoke) VNet."
  type        = string
  default     = "192.168.32.0/19"

  validation {
    condition     = can(cidrhost(var.data_vnet_prefix, 0))
    error_message = "data_vnet_prefix must be a valid CIDR."
  }
}

variable "data_vnet_public_subnet_prefix" {
  description = "Subnet of the data VNet for the test VM."
  type        = string
  default     = "192.168.41.0/24"
}

# -----------------------------------------------------------------
# VyOS instances

variable "vyos_01_public_nic_ip_address" {
  description = "Static private IP of the VyOS 01 public (eth0) NIC."
  type        = string
  default     = "192.168.1.11"
}

variable "vyos_01_priv_nic_ip_address" {
  description = "Static private IP of the VyOS 01 private (eth1) NIC."
  type        = string
  default     = "192.168.11.11"
}

variable "vyos_02_public_nic_ip_address" {
  description = "Static private IP of the VyOS 02 public (eth0) NIC."
  type        = string
  default     = "192.168.2.11"
}

variable "vyos_02_priv_nic_ip_address" {
  description = "Static private IP of the VyOS 02 private (eth1) NIC."
  type        = string
  default     = "192.168.21.11"
}

variable "vyos_vm_size" {
  description = "Size of the VyOS VMs. Must support accelerated networking."
  type        = string
  default     = "Standard_D2s_v5"
}

variable "vyos_zones" {
  description = "Availability zones for VyOS 01 and VyOS 02 (two values). Set to [] in regions without zones."
  type        = list(string)
  default     = ["1", "2"]

  validation {
    condition     = length(var.vyos_zones) == 0 || length(var.vyos_zones) == 2
    error_message = "vyos_zones must contain two zones (e.g. [\"1\", \"2\"]) or be empty."
  }
}

variable "os_disk_type" {
  description = "Storage account type for the OS disks."
  type        = string
  default     = "StandardSSD_LRS"

  validation {
    condition     = contains(["Standard_LRS", "StandardSSD_LRS", "Premium_LRS"], var.os_disk_type)
    error_message = "os_disk_type must be Standard_LRS, StandardSSD_LRS or Premium_LRS."
  }
}

variable "image_publisher" {
  description = "VyOS Marketplace image publisher."
  type        = string
  default     = "sentriumsl"
}

variable "image_offer" {
  description = "VyOS Marketplace image offer (legacy name, contains current releases)."
  type        = string
  default     = "vyos-1-2-lts-on-azure"
}

variable "image_sku" {
  description = "VyOS Marketplace image SKU / plan. 'vyos-1-3' contains the VyOS 1.4.x and 1.5.x releases (legacy name)."
  type        = string
  default     = "vyos-1-3"
}

variable "image_version" {
  description = "VyOS image version (requires 1.4 or later). List: az vm image list --location <location> --publisher sentriumsl --offer vyos-1-2-lts-on-azure --sku vyos-1-3 --all -o table"
  type        = string
  default     = "1.5.1"

  validation {
    condition     = can(regex("^1\\.([4-9]|[1-9][0-9])\\.", var.image_version))
    error_message = "This module requires VyOS 1.4 or later (image_version 1.4.x, 1.5.x, ...)."
  }
}

variable "vyos_bgp_as_number" {
  description = "BGP AS number of the Azure VyOS instances (must not be 65515, used by Route Server)."
  type        = number
  default     = 65002

  validation {
    condition     = var.vyos_bgp_as_number >= 1 && var.vyos_bgp_as_number <= 4294967295 && var.vyos_bgp_as_number != 65515
    error_message = "vyos_bgp_as_number must be a valid AS number other than 65515."
  }
}

# -----------------------------------------------------------------
# Test VM (data VNet)

variable "ubuntu_vm_size" {
  description = "Size of the Ubuntu test VM."
  type        = string
  default     = "Standard_B2s"
}

# -----------------------------------------------------------------
# On-prem data center

variable "on_prem_bgp_as_number" {
  description = "BGP AS number of the on-prem VyOS."
  type        = number
  default     = 65001

  validation {
    condition     = var.on_prem_bgp_as_number >= 1 && var.on_prem_bgp_as_number <= 4294967295 && var.on_prem_bgp_as_number != 65515
    error_message = "on_prem_bgp_as_number must be a valid AS number other than 65515."
  }
}

variable "on_prem_ipsec_id" {
  description = "IPsec identity of the on-prem VyOS (its local-id). The on-prem VyOS initiates both tunnels, so its public IP can be dynamic or behind NAT."
  type        = string
  default     = "VyOS_On-Prem"

  validation {
    condition     = length(var.on_prem_ipsec_id) > 0 && !can(regex("['\\s]", var.on_prem_ipsec_id))
    error_message = "on_prem_ipsec_id must not be empty and must not contain spaces or single quotes."
  }
}
