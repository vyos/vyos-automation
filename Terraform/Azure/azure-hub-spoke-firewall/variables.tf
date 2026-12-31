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
  description = "Azure region (e.g. westeurope). Use a region with availability zones, or set vyos_zones = []."
  type        = string
}

variable "resource_group" {
  description = "Name of an existing Azure Resource Group."
  type        = string
}

variable "prefix" {
  description = "Prefix for all resource names."
  type        = string
  default     = "vyos-hub"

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

# -----------------------------------------------------------------
# Credentials and access

variable "admin_username" {
  description = "Administrator user name for all VMs."
  type        = string
  default     = "adminuser"
}

variable "admin_password" {
  description = "Administrator password for all VMs. Terraform prompts for it, or set TF_VAR_admin_password."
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
  description = "CIDR allowed to SSH into the VyOS instances. Leave null to auto-detect your current public IP."
  type        = string
  default     = null

  validation {
    condition     = var.ssh_allowed_cidr == null || can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "ssh_allowed_cidr must be a valid CIDR, e.g. 203.0.113.10/32."
  }
}

variable "ipsec_allowed_cidr" {
  description = "Source allowed to reach the IPsec ports. Use \"*\" for a dynamic on-prem IP, or restrict it."
  type        = string
  default     = "*"

  validation {
    condition     = var.ipsec_allowed_cidr == "*" || can(cidrhost(var.ipsec_allowed_cidr, 0))
    error_message = "ipsec_allowed_cidr must be \"*\" or a valid CIDR."
  }
}

# -----------------------------------------------------------------
# Hub VNet

variable "hub_vnet_prefix" {
  description = "Address space of the hub VNet."
  type        = string
  default     = "10.100.0.0/16"
}

variable "hub_untrust_subnet_prefix" {
  description = "Untrust subnet: VyOS eth0 (internet, IPsec, public load balancer backend)."
  type        = string
  default     = "10.100.0.0/24"
}

variable "hub_trust_subnet_prefix" {
  description = "Trust subnet: VyOS eth1 and the internal load balancer frontend for the spokes."
  type        = string
  default     = "10.100.1.0/24"
}

variable "hub_dmz_nva_subnet_prefix" {
  description = "DMZ transit subnet: VyOS eth2 and the internal load balancer frontend for the DMZ."
  type        = string
  default     = "10.100.2.0/24"
}

variable "hub_dmz_workload_subnet_prefix" {
  description = "DMZ workload subnet: published servers (the sample web server uses the .10 address)."
  type        = string
  default     = "10.100.3.0/24"
}

# -----------------------------------------------------------------
# Spoke VNet (internal workloads)

variable "spoke_vnet_prefix" {
  description = "Address space of the spoke VNet."
  type        = string
  default     = "10.101.0.0/16"
}

variable "spoke_workload_subnet_prefix" {
  description = "Workload subnet in the spoke VNet."
  type        = string
  default     = "10.101.1.0/24"
}

# -----------------------------------------------------------------
# On-prem (spoke reached over IPsec + BGP)

variable "on_prem_prefixes" {
  description = "On-prem LAN prefixes. Used only in the spoke NSG; routing to on-prem is learned via BGP on VyOS."
  type        = list(string)
  default     = ["192.168.0.0/16"]

  validation {
    condition     = alltrue([for c in var.on_prem_prefixes : can(cidrhost(c, 0))])
    error_message = "on_prem_prefixes must contain valid CIDRs."
  }
}

variable "on_prem_ipsec_id" {
  description = "IPsec identity of the on-prem VyOS (its local-id). The on-prem VyOS initiates both tunnels."
  type        = string
  default     = "VyOS_On-Prem"

  validation {
    condition     = length(var.on_prem_ipsec_id) > 0 && !can(regex("['\\s]", var.on_prem_ipsec_id))
    error_message = "on_prem_ipsec_id must not be empty and must not contain spaces or single quotes."
  }
}

variable "on_prem_bgp_as_number" {
  description = "BGP AS number of the on-prem VyOS."
  type        = number
  default     = 65001
}

variable "vyos_bgp_as_number" {
  description = "BGP AS number of the Azure VyOS instances."
  type        = number
  default     = 65002
}

# -----------------------------------------------------------------
# VyOS instances

variable "vyos_vm_size" {
  description = "VyOS VM size. Must support 3 NICs and accelerated networking (e.g. Standard_DS3_v2, Standard_D8s_v5)."
  type        = string
  default     = "Standard_DS3_v2"
}

variable "vyos_zones" {
  description = "Availability zones for VyOS 01 and 02 (two values). Set to [] in regions without zones."
  type        = list(string)
  default     = ["1", "2"]

  validation {
    condition     = length(var.vyos_zones) == 0 || length(var.vyos_zones) == 2
    error_message = "vyos_zones must contain two zones or be empty."
  }
}

variable "os_disk_type" {
  description = "Storage account type for the OS disks."
  type        = string
  default     = "StandardSSD_LRS"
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
  description = "VyOS Marketplace image SKU / plan. 'vyos-1-3' contains the VyOS 1.4.x and 1.5.x releases."
  type        = string
  default     = "vyos-1-3"
}

variable "image_version" {
  description = "VyOS image version (requires 1.5 or later for the firewall syntax used here)."
  type        = string
  default     = "1.5.1"

  validation {
    condition     = can(regex("^1\\.([5-9]|[1-9][0-9])\\.", var.image_version))
    error_message = "This module requires VyOS 1.5 or later."
  }
}

# -----------------------------------------------------------------
# Test VMs

variable "deploy_test_vms" {
  description = "Deploy an Ubuntu VM in the spoke and an nginx web server in the DMZ for testing."
  type        = bool
  default     = true
}

variable "test_vm_size" {
  description = "Size of the test VMs."
  type        = string
  default     = "Standard_B2s"
}
