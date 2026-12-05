# The stage account denies public data-plane access, and sn1 already holds the VM and private endpoints.
# The decoder therefore runs on the SHIR VM, beside the integration runtime, not inside it.
locals {
  open_data_datasets = {
    for key, dataset in local.project.scopes.datasets : key => dataset.open_data
    if try(dataset.open_data.provider, null) == "knmi" && try(dataset.snowflake_account, null) == local.azure_snowflake.name
  }
}
resource "azurerm_role_assignment" "knmi_decode_blob" {
  for_each             = local.open_data_datasets
  scope                = local.azure_sflz.containers[each.key][local.project.layers.source.azure.container].id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_windows_virtual_machine.shir.identity[0].principal_id
  principal_type       = "ServicePrincipal"
}
module "knmi_decode_blob_rbac" {
  for_each             = local.open_data_datasets
  source               = "../../../catalog/terraform/modules/az/wait_for_rbac"
  scope                = azurerm_role_assignment.knmi_decode_blob[each.key].scope
  role_definition_name = "Storage Blob Data Contributor"
  object_id            = azurerm_windows_virtual_machine.shir.identity[0].principal_id
  assignment_id        = azurerm_role_assignment.knmi_decode_blob[each.key].id
}
resource "terraform_data" "knmi_decode_script" {
  for_each = local.open_data_datasets
  input    = "${filesha256("${path.module}/scripts/knmi_decode.py")}:${filesha256("${path.module}/scripts/install-knmi-decode.ps1.tftpl")}"
}
resource "azurerm_virtual_machine_run_command" "knmi_decode" {
  for_each           = local.open_data_datasets
  name               = "decode-${each.key}"
  location           = azurerm_windows_virtual_machine.shir.location
  virtual_machine_id = azurerm_windows_virtual_machine.shir.id
  source {
    script = templatefile("${path.module}/scripts/install-knmi-decode.ps1.tftpl", {
      python = file("${path.module}/scripts/knmi_decode.py")
    })
  }
  parameter {
    name  = "storageAccount"
    value = local.azure_sflz.resource_names.az.ext_stage
  }
  parameter {
    name  = "container"
    value = "${each.key}-${local.project.layers.source.azure.container}"
  }
  parameter {
    name  = "datasetKey"
    value = each.key
  }
  parameter {
    name  = "datasetName"
    value = each.value.dataset_name
  }
  parameter {
    name  = "datasetVersion"
    value = each.value.dataset_version
  }
  parameter {
    name  = "scheduleMinutes"
    value = tostring(each.value.schedule_minutes)
  }
  output_blob_uri = "${azurerm_storage_account.util.primary_blob_endpoint}${azurerm_storage_container.shir_vm.name}/decode-${each.key}.stdout"
  error_blob_uri  = "${azurerm_storage_account.util.primary_blob_endpoint}${azurerm_storage_container.shir_vm.name}/decode-${each.key}.stderr"
  depends_on      = [module.knmi_decode_blob_rbac, azurerm_virtual_machine_run_command.shir_install]
  lifecycle {
    replace_triggered_by = [
      azurerm_windows_virtual_machine.shir.id,
      terraform_data.knmi_decode_script[each.key],
    ]
    postcondition {
      condition     = try(self.instance_view[0].exit_code, 1) == 0
      error_message = "KNMI decode install failed: ${try(self.instance_view[0].error_message, "no instance view")}"
    }
  }
  timeouts {
    create = "45m"
    update = "45m"
  }
}
