# predecessor remote state; `datafactory-owner-p12` lives in `kv-xyz9-azhubs`
data "azurerm_key_vault_secret" "owner_p12" {
  name         = local.config.projects.azhubs.client.p12.name
  key_vault_id = local.config.projects.azhubs.vault.id
  provider     = azurerm.corp
}
data "terraform_remote_state" "am_sfbootstrap" {
  backend = "azurerm"
  config = {
    resource_group_name  = var.resource_group_name
    storage_account_name = var.storage_account_name
    container_name       = var.project_name
    key                  = "ab-sfbootstrap.tfstate"
    use_azuread_auth     = true
    subscription_id      = split("/", var.corp_vault_id)[2]
    tenant_id            = var.tenant_id
  }
}
data "azurerm_key_vault_secret" "snowflake" {
  for_each = toset(flatten([
    for account in local.snowflake_accounts : [
      account.provisioner.secret_names.private_key,
      account.scim.pat_secret_name,
    ]
  ]))
  name         = each.value
  key_vault_id = local.config.roots["ab-sfbootstrap"].project_vault_id
}
module "project_roles" {
  source          = "../../../catalog/terraform/modules/scope_enumerator"
  tree            = try(local.project.scopes, {})
  enum_key        = "roles"
  enum_value_name = "role"
  segment_translations = {
    datasets = "dataset"
  }
}


# Provider aliases cannot be for_each'd. `az1` keeps accountadmin/securityadmin/sysadmin; `aw1` uses the aw1_ aliases.
module "sflz_az1" {
  source            = "./sflz"
  account           = local.snowflake_accounts["az1"]
  config            = local.config
  project           = local.project
  tenant_id         = var.tenant_id
  private_dns_rg_id = local.private_dns_rg_id
  entra_groups      = local.entra_groups
  client_p12        = data.azurerm_key_vault_secret.owner_p12.value
  scim_pat          = data.azurerm_key_vault_secret.snowflake[local.snowflake_accounts["az1"].scim.pat_secret_name].value
  providers = {
    snowflake.accountadmin  = snowflake.accountadmin
    snowflake.securityadmin = snowflake.securityadmin
    snowflake.sysadmin      = snowflake.sysadmin
  }
}
module "sflz_aw1" {
  source            = "./sflz"
  account           = local.snowflake_accounts["aw1"]
  config            = local.config
  project           = local.project
  tenant_id         = var.tenant_id
  private_dns_rg_id = local.private_dns_rg_id
  entra_groups      = local.entra_groups
  client_p12        = data.azurerm_key_vault_secret.owner_p12.value
  scim_pat          = data.azurerm_key_vault_secret.snowflake[local.snowflake_accounts["aw1"].scim.pat_secret_name].value
  providers = {
    snowflake.accountadmin  = snowflake.aw1_accountadmin
    snowflake.securityadmin = snowflake.aw1_securityadmin
    snowflake.sysadmin      = snowflake.aw1_sysadmin
  }
}

# Create Entra groups `sg-datafactory-*` once; each Snowflake account SSO app assigns them
resource "azuread_group" "project_roles" {
  for_each         = module.project_roles.by_key
  display_name     = "sg-${var.project_name}-${each.value.name}"
  description      = "security group for the ${each.value.name} role in the snowflake account"
  owners           = toset([local.config.projects.azhubs.owner_user.object_id, local.config.projects.azhubs.client.service_principal.object_id])
  security_enabled = true
}

