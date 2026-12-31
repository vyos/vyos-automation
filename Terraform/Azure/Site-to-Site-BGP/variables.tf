# Subscription info TEMP

variable "subscription_id" {
  description = "Azure subscription ID. Leave null to use the ARM_SUBSCRIPTION_ID environment variable."
  type        = string
  default     = null
  
  validation {
    condition     = var.subscription_id == null || can(regex("^[0-9a-fA-F-]{36}$", var.subscription_id))
    error_message = "subscription_id must be a subscription GUID."
  }
}

# General Variables

variable "location" {
  description = "The region where all resources will deploy"
  default     = "West Europe"
}

variable "resource_group" {
  description = "The name of your Azure Resource Group."
  type        = string
}

variable "vm_size" {
  description = "Specifies the size of the virtual machine."
  default     = "Standard_B2s"
}

variable "tags" {
  description = "A map of tags to add to all resources"
  type        = map(string)
  default = {
    environment = "Test"
    project     = "VyOS sample VPN"
    owner       = "VyOS Networks"
    created-by  = "Terraform"
  }
}

variable "prefix" {
  default = "VPN-Instance"
}

variable "dns_1" {
  default = "8.8.8.8"
}

variable "dns_2" {
  default = "8.8.4.4"
}

# -----------------------------------------------------------------
# Variables related credentials
variable "admin_username" {
  description = "Administrator user name"
  default     = "vyos"
}

variable "admin_password" {
  description = "Admin password for the VMs"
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

variable "ssh_allowed_cidr" {
  description = "CIDR allowed to SSH into VyOS. Leave null to auto-detect your current public IP."
  type        = string
  default     = null

  validation {
    condition     = var.ssh_allowed_cidr == null || can(cidrhost(var.ssh_allowed_cidr, 0))
    error_message = "ssh_allowed_cidr must be a valid CIDR, e.g. 203.0.113.10/32."
  }

}

variable "ipsec_psk" {
  description = "IPsec pre-shared key. Must match the on-prem VyOS. Terraform prompts for it, or set TF_VAR_ipsec_psk."
  type        = string
  sensitive   = true
}

# -----------------------------------------------------------------
# Variables related image selection

variable "image_publisher" {
  description = "Name of the publisher of the image (az vm image list)"
  default     = "sentriumsl"
}

variable "image_offer" {
  description = "Name of the offer (az vm image list)"
  default     = "vyos-1-2-lts-on-azure"
}

variable "image_sku" {
  description = "Image SKU to apply (az vm image list)"
  default     = "vyos-1-3"
}

variable "image_version" {
  description = "Version of the image to apply (az vm image list)"
  default     = "1.4.0"
}

variable "os_disk_type" {
  description = "The type of OS disk to create. Valid options are Standard_LRS, StandardSSD_LRS, Premium_LRS, UltraSSD_LRS."
  default     = "Standard_LRS"
}


# -----------------------------------------------------
# Variables related Virtual Networks

# VNet 01

variable "vnet_01_name" {
  description = "Name of the virtual network."
  type        = string
  default     = "Net-01"
}

variable "vnet_01_address_prefix" {
  description = "Address space of the virtual network."
  type        = string
  default     = "10.1.0.0/16"

  validation {
    condition     = can(cidrhost(var.vnet_01_address_prefix, 0))
    error_message = "vnet_01_address_prefix must be a valid CIDR."
  }
}

variable "vnet_01_priv_subnet_prefix" {
  description = "Address prefix of the private subnet."
  type        = string
  default     = "10.1.1.0/24"

  validation {
    condition     = can(cidrhost(var.vnet_01_priv_subnet_prefix, 0))
    error_message = "vnet_01_priv_subnet_prefix must be a valid CIDR."
  }
}

variable "vnet_01_pub_subnet_prefix" {
  description = "Address prefix of the public subnet."
  type        = string
  default     = "10.1.11.0/24"

  validation {
    condition     = can(cidrhost(var.vnet_01_pub_subnet_prefix, 0))
    error_message = "vnet_01_pub_subnet_prefix must be a valid CIDR."
  }
}

variable "vnet_01_bgp_as_number" {
  description = "BGP AS number of the Azure VyOS."
  type        = number
  default     = 65001

  validation {
    condition     = var.vnet_01_bgp_as_number >= 1 && var.vnet_01_bgp_as_number <= 4294967295
    error_message = "vnet_01_bgp_as_number must be a valid AS number."
  }
}

# On Prem Data Center

variable "on_prem_bgp_as_number" {
  description = "BGP AS number of the on-prem VyOS."
  type        = number
  default     = 65002

  validation {
    condition     = var.on_prem_bgp_as_number >= 1 && var.on_prem_bgp_as_number <= 4294967295
    error_message = "on_prem_bgp_as_number must be a valid AS number."
  }
}

variable "on_prem_ipsec_id" {
  description = "IPsec identity of the on-prem VyOS (its local-id). The on-prem VyOS initiates the tunnel, so its public IP can be dynamic or behind NAT."
  type        = string
  default     = "onprem-vyos"

  validation {
    condition     = length(var.on_prem_ipsec_id) > 0 && !can(regex("['\\s]", var.on_prem_ipsec_id))
    error_message = "on_prem_ipsec_id must not be empty and must not contain spaces or single quotes."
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
