provider "azurerm" {
  features {}

  # Leave var.subscription_id null to use ARM_SUBSCRIPTION_ID:
  #   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
  subscription_id = var.subscription_id
}
