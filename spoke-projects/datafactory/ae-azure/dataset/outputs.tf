output "dataset" {
  value = {
    id             = module.adf.factory_id
    name           = module.adf.factory_name
    principal_id   = module.adf.principal_id
    resource_group = var.resource_group.name
    adf_user       = snowflake_service_user.adf.name
    deploy         = module.adf.deploy
  }
}
