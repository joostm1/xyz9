terraform {
  required_providers {
    snowflake = {
      source                = "snowflakedb/snowflake"
      configuration_aliases = [snowflake.accountadmin]
    }
    azurerm = {
      source = "hashicorp/azurerm"
    }
  }
}
