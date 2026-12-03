locals {
  dataset_keys = keys(try(local.config.scopes.datasets, {}))
  dataset_key  = length(local.dataset_keys) == 1 ? local.dataset_keys[0] : ""
}
# The storage account and its private endpoints can live in only one group, so this account must have one dataset.
resource "terraform_data" "one_dataset_per_stage" {
  lifecycle {
    precondition {
      condition     = length(local.dataset_keys) == 1
      error_message = "The external stage lives in one resource group, so this Snowflake account must have exactly one dataset. Got: ${join(", ", sort(local.dataset_keys))}."
    }
  }
}
# Create `rg-${project}-${dataset}` for this account's external stage and grant the azhubs owner group Owner
resource "azurerm_resource_group" "dataset" {
  name       = "rg-${local.project.name}-${local.dataset_key}"
  location   = local.config.projects.azhubs.spoke.rg.location
  depends_on = [terraform_data.one_dataset_per_stage]
}
resource "azurerm_role_assignment" "rg_owner" {
  scope                = azurerm_resource_group.dataset.id
  role_definition_name = "Owner"
  principal_id         = local.config.projects.azhubs.owner_group.object_id
}
