variable "account" {
  type = any
}
variable "config" {
  type = any
}
variable "project" {
  type = any
}
variable "tenant_id" {
  type = string
}
variable "private_dns_rg_id" {
  type = string
}
variable "entra_groups" {
  type = any
}
variable "client_p12" {
  type      = string
  sensitive = true
}
variable "resource_names" {
  type = any
}
locals {
  config                   = var.config
  resource_names           = var.resource_names
  private_dns_rg_id        = var.private_dns_rg_id
  privatelink              = var.account.privatelink
  privatelink_config       = var.account.privatelink_config
  privatelink_account_host = var.account.privatelink_account_host
  privatelink_account_zone = var.account.privatelink_account_zone
}
