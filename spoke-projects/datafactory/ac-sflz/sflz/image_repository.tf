# One image repository per dataset schema that declares one. SOURCE.IMAGES is that dataset's registry.
locals {
  dataset_image_repositories = {
    for item in flatten([
      for schema_key, schema in local.dataset_schema_catalog : [
        for dataset_key in keys(local.config.scopes.datasets) : {
          schema_id = "${dataset_key}-${upper(schema_key)}"
          name      = schema.image_repository.name
          comment   = schema.image_repository.comment
        }
      ] if can(schema.image_repository.name)
    ]) : item.schema_id => item
  }
  dataset_image_repository_role_grants = {
    for item in flatten([
      for schema_key, schema in local.dataset_schema_catalog : [
        for role, privileges in try(schema.image_repository.privileges.dataset_roles, {}) : [
          for dataset_key in keys(local.config.scopes.datasets) : {
            schema_id  = "${dataset_key}-${upper(schema_key)}"
            role_id    = "dataset-${dataset_key}-${role}"
            privileges = privileges
          }
        ]
      ] if can(schema.image_repository.name)
    ]) : "${item.schema_id}-${item.role_id}" => item
  }
}
resource "snowflake_image_repository" "dataset" {
  for_each = local.dataset_image_repositories
  name     = each.value.name
  database = snowflake_schema.dataset[each.key].database
  schema   = snowflake_schema.dataset[each.key].name
  comment  = each.value.comment
  provider = snowflake.sysadmin
}
resource "snowflake_grant_privileges_to_account_role" "dataset_image_repository" {
  for_each          = local.dataset_image_repository_role_grants
  account_role_name = snowflake_account_role.project_roles[each.value.role_id].name
  privileges        = each.value.privileges
  on_schema_object {
    object_type = "IMAGE REPOSITORY"
    object_name = snowflake_image_repository.dataset[each.value.schema_id].fully_qualified_name
  }
  provider = snowflake.securityadmin
}
