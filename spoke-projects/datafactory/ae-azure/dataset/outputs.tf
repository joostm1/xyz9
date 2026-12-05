output "dataset" {
  value = {
    id             = module.adf.factory_id
    name           = module.adf.factory_name
    principal_id   = module.adf.principal_id
    resource_group = var.resource_group.name
    vault_id       = azurerm_key_vault.this.id
    vault_name     = azurerm_key_vault.this.name
    adf_user       = snowflake_service_user.adf.name
    deploy         = module.adf.deploy
    open_data = one([
      for key, table in snowflake_table.observations : {
        table = table.fully_qualified_name
        pipe  = snowflake_pipe.observations[key].fully_qualified_name
        stage = snowflake_stage_external_azure.parquet[key].fully_qualified_name
      }
    ])
  }
}
