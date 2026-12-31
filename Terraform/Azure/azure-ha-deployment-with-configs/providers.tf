provider "azurerm" {
  features {}

  # azurerm v4 requires a subscription ID. Leave var.subscription_id null to use
  # the ARM_SUBSCRIPTION_ID environment variable instead:
  #   export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
  subscription_id = var.subscription_id
}
