# Terraform and provider version constraints.
# Commit the generated .terraform.lock.hcl after `terraform init`.

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.0, < 5.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }

  # Optional: remote state in Azure Storage (uncomment and adjust).
  # backend "azurerm" {
  #   resource_group_name  = "<STATE_RG>"
  #   storage_account_name = "<STATE_STORAGE_ACCOUNT>"
  #   container_name       = "tfstate"
  #   key                  = "vyos-automation/azure/site-to-site-bgp.tfstate"
  #   use_azuread_auth     = true
  # }
}