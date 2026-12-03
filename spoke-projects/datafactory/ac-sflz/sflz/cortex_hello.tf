# Create the `HELLO_WORLD` agent from `agent_spec.yaml`.
# That file is what `ALTER AGENT HELLO_WORLD ADD VERSION FROM @<git_repository>/<path>` imports after `COMMIT` removes `LIVE`; then `MODIFY VERSION ... SET ALIAS` moves traffic.
# This resource keeps editing `LIVE`. Do not `CREATE OR REPLACE` it from CI. `INT_API_GIT_DBT` stays the Git HTTPS integration for the `.dbt` repos and is not wired to this agent.
resource "snowflake_cortex_agent" "hello_world" {
  database      = snowflake_database.platform_db.name
  schema        = snowflake_schema.platform_schemas["examples"].name
  name          = "HELLO_WORLD"
  specification = file("${path.module}/agent_spec.yaml")
  comment       = "Learning agent with no tools. Reply is Hello, world."
  profile {
    display_name = "Hello world"
  }
  provider = snowflake.sysadmin
}
# Grant `SNOWFLAKE.CORTEX_AGENT_USER` to `PLATFORM_ENGINEER` so that role can call `HELLO_WORLD`
resource "snowflake_grant_database_role" "hello_world_cortex_agent_user" {
  database_role_name = "\"SNOWFLAKE\".\"CORTEX_AGENT_USER\""
  parent_role_name   = snowflake_account_role.project_roles["platform-engineer"].name
  provider           = snowflake.accountadmin
}
