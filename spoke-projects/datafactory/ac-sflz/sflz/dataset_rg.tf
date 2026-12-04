# An account can have at most 10 datasets. Zero datasets means no dataset resource group.
resource "terraform_data" "dataset_limit" {
  lifecycle {
    precondition {
      condition     = length(nonsensitive(toset(keys(local.account_datasets)))) <= 10
      error_message = "Snowflake account ${var.account.name} has ${length(nonsensitive(toset(keys(local.account_datasets))))} datasets. An account can have at most 10."
    }
  }
}
# Create `rg-${project}-${dataset}` for the dataset factory and vault, and grant the azhubs owner group Owner
resource "azurerm_resource_group" "dataset" {
  for_each   = nonsensitive(toset(keys(local.account_datasets)))
  name       = "rg-${local.project.name}-${each.value}"
  location   = local.config.projects.azhubs.spoke.rg.location
  depends_on = [terraform_data.dataset_limit]
}
resource "azurerm_role_assignment" "dataset_rg_owner" {
  for_each             = nonsensitive(toset(keys(local.account_datasets)))
  scope                = azurerm_resource_group.dataset[each.value].id
  role_definition_name = "Owner"
  principal_id         = local.config.projects.azhubs.owner_group.object_id
}
