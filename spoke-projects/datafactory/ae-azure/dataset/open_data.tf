# KNMI Open Data: ADF lands NetCDF, Snowpipe loads only the parquet prefix.
# SOURCE is created here while the shared dataset schema resources in ac-sflz are still disabled.
locals {
  open_data_enabled = var.open_data != null
  open_data = local.open_data_enabled ? var.open_data : {
    provider            = ""
    dataset_name        = ""
    dataset_version     = ""
    schedule_minutes    = 10
    api_key_secret_name = ""
  }
  open_data_ids = local.open_data_enabled ? toset(["this"]) : toset([])
  raw_folder    = "raw/${local.open_data.dataset_name}"
  open_data_files = local.open_data_enabled ? {
    ls_knmi_open_data = {
      file = "linkedService/ls_knmi_open_data.json"
      content = jsonencode({
        name = "ls_knmi_open_data"
        type = "Microsoft.DataFactory/factories/linkedservices"
        properties = {
          connectVia = {
            referenceName = var.names.shir_ir
            type          = "IntegrationRuntimeReference"
          }
          type = "RestService"
          typeProperties = {
            url                               = "https://api.dataplatform.knmi.nl/open-data/v1/"
            enableServerCertificateValidation = true
            authenticationType                = "Anonymous"
            authHeaders = {
              Authorization = {
                type = "AzureKeyVaultSecret"
                store = {
                  referenceName = "ls_vault_${var.dataset_key}"
                  type          = "LinkedServiceReference"
                }
                secretName = local.open_data.api_key_secret_name
              }
            }
          }
        }
      })
    }
    ls_http_file = {
      file = "linkedService/ls_http_file.json"
      content = jsonencode({
        name = "ls_http_file"
        type = "Microsoft.DataFactory/factories/linkedservices"
        properties = {
          connectVia = {
            referenceName = var.names.shir_ir
            type          = "IntegrationRuntimeReference"
          }
          parameters = {
            fileUrl = { type = "String" }
          }
          type = "HttpServer"
          typeProperties = {
            url = {
              value = "@linkedService().fileUrl"
              type  = "Expression"
            }
            enableServerCertificateValidation = true
            authenticationType                = "Anonymous"
          }
        }
      })
    }
    ds_http_file = {
      file = "dataset/ds_http_file.json"
      content = jsonencode({
        name = "ds_http_file"
        type = "Microsoft.DataFactory/factories/datasets"
        properties = {
          linkedServiceName = {
            referenceName = "ls_http_file"
            type          = "LinkedServiceReference"
            parameters = {
              fileUrl = {
                value = "@dataset().fileUrl"
                type  = "Expression"
              }
            }
          }
          parameters = {
            fileUrl = { type = "String" }
          }
          type = "Binary"
          typeProperties = {
            location = {
              type        = "HttpServerLocation"
              relativeUrl = ""
            }
          }
        }
      })
    }
    ds_raw_nc = {
      file = "dataset/ds_raw_nc.json"
      content = jsonencode({
        name = "ds_raw_nc"
        type = "Microsoft.DataFactory/factories/datasets"
        properties = {
          linkedServiceName = {
            referenceName = "ls_blob_ext_stage"
            type          = "LinkedServiceReference"
          }
          parameters = {
            fileName = { type = "String" }
          }
          type = "Binary"
          typeProperties = {
            location = {
              type       = "AzureBlobStorageLocation"
              container  = var.ingest_container_name
              folderPath = local.raw_folder
              fileName = {
                value = "@dataset().fileName"
                type  = "Expression"
              }
            }
          }
        }
      })
    }
    ds_watermark = {
      file = "dataset/ds_watermark.json"
      content = jsonencode({
        name = "ds_watermark"
        type = "Microsoft.DataFactory/factories/datasets"
        properties = {
          linkedServiceName = {
            referenceName = "ls_blob_ext_stage"
            type          = "LinkedServiceReference"
          }
          type = "Json"
          typeProperties = {
            location = {
              type       = "AzureBlobStorageLocation"
              container  = var.ingest_container_name
              folderPath = "control"
              fileName   = "watermark.json"
            }
          }
        }
      })
    }
    pipeline = {
      file = "pipeline/pl_knmi_open_data.json"
      content = jsonencode({
        name = "pl_knmi_open_data"
        type = "Microsoft.DataFactory/factories/pipelines"
        properties = {
          description = "List new KNMI Open Data files from the watermark, then binary-copy each NetCDF object into the raw prefix. A missing watermark loads the single latest file."
          parameters = {
            datasetName = {
              type         = "String"
              defaultValue = local.open_data.dataset_name
            }
            datasetVersion = {
              type         = "String"
              defaultValue = local.open_data.dataset_version
            }
          }
          variables = {
            watermark = {
              type         = "String"
              defaultValue = "NONE"
            }
          }
          activities = [
            {
              name = "Watermark exists"
              type = "GetMetadata"
              typeProperties = {
                dataset = {
                  referenceName = "ds_watermark"
                  type          = "DatasetReference"
                }
                fieldList = ["exists"]
                storeSettings = {
                  type = "AzureBlobStorageReadSettings"
                }
              }
            },
            {
              name = "Read watermark if present"
              type = "IfCondition"
              dependsOn = [{
                activity             = "Watermark exists"
                dependencyConditions = ["Succeeded"]
              }]
              typeProperties = {
                expression = {
                  value = "@activity('Watermark exists').output.exists"
                  type  = "Expression"
                }
                ifTrueActivities = [
                  {
                    name = "Read watermark"
                    type = "Lookup"
                    typeProperties = {
                      dataset = {
                        referenceName = "ds_watermark"
                        type          = "DatasetReference"
                      }
                      firstRowOnly = true
                    }
                  },
                  {
                    name = "Set watermark"
                    type = "SetVariable"
                    dependsOn = [{
                      activity             = "Read watermark"
                      dependencyConditions = ["Succeeded"]
                    }]
                    typeProperties = {
                      variableName = "watermark"
                      value = {
                        value = "@activity('Read watermark').output.firstRow.filename"
                        type  = "Expression"
                      }
                    }
                  },
                ]
                ifFalseActivities = [
                  {
                    name = "Reset watermark"
                    type = "SetVariable"
                    typeProperties = {
                      variableName = "watermark"
                      value        = "NONE"
                    }
                  },
                ]
              }
            },
            {
              name = "List files"
              type = "WebActivity"
              dependsOn = [{
                activity             = "Read watermark if present"
                dependencyConditions = ["Succeeded"]
              }]
              linkedServiceName = {
                referenceName = "ls_knmi_open_data"
                type          = "LinkedServiceReference"
              }
              typeProperties = {
                method = "GET"
                relativeUrl = {
                  value = "@concat('datasets/', pipeline().parameters.datasetName, '/versions/', pipeline().parameters.datasetVersion, '/files?', if(equals(variables('watermark'), 'NONE'), 'maxKeys=1&orderBy=created&sorting=desc', concat('maxKeys=50&orderBy=filename&sorting=asc&begin=', variables('watermark'))))"
                  type  = "Expression"
                }
              }
            },
            {
              name = "New files"
              type = "Filter"
              dependsOn = [{
                activity             = "List files"
                dependencyConditions = ["Succeeded"]
              }]
              typeProperties = {
                items = {
                  value = "@activity('List files').output.files"
                  type  = "Expression"
                }
                condition = {
                  value = "@not(equals(item().filename, variables('watermark')))"
                  type  = "Expression"
                }
              }
            },
            {
              name = "Copy files"
              type = "ForEach"
              dependsOn = [{
                activity             = "New files"
                dependencyConditions = ["Succeeded"]
              }]
              typeProperties = {
                isSequential = true
                items = {
                  value = "@activity('New files').output.value"
                  type  = "Expression"
                }
                activities = [
                  {
                    name = "Get file url"
                    type = "WebActivity"
                    linkedServiceName = {
                      referenceName = "ls_knmi_open_data"
                      type          = "LinkedServiceReference"
                    }
                    typeProperties = {
                      method = "GET"
                      relativeUrl = {
                        value = "@concat('datasets/', pipeline().parameters.datasetName, '/versions/', pipeline().parameters.datasetVersion, '/files/', item().filename, '/url')"
                        type  = "Expression"
                      }
                    }
                  },
                  {
                    name = "Copy file"
                    type = "Copy"
                    dependsOn = [{
                      activity             = "Get file url"
                      dependencyConditions = ["Succeeded"]
                    }]
                    typeProperties = {
                      source = {
                        type = "BinarySource"
                        storeSettings = {
                          type          = "HttpReadSettings"
                          requestMethod = "GET"
                        }
                      }
                      sink = {
                        type = "BinarySink"
                        storeSettings = {
                          type = "AzureBlobStorageWriteSettings"
                        }
                      }
                    }
                    inputs = [{
                      referenceName = "ds_http_file"
                      type          = "DatasetReference"
                      parameters = {
                        fileUrl = {
                          value = "@activity('Get file url').output.temporaryDownloadUrl"
                          type  = "Expression"
                        }
                      }
                    }]
                    outputs = [{
                      referenceName = "ds_raw_nc"
                      type          = "DatasetReference"
                      parameters = {
                        fileName = {
                          value = "@item().filename"
                          type  = "Expression"
                        }
                      }
                    }]
                  },
                ]
              }
            },
            {
              name = "Has new files"
              type = "IfCondition"
              dependsOn = [{
                activity             = "Copy files"
                dependencyConditions = ["Succeeded"]
              }]
              typeProperties = {
                expression = {
                  value = "@greater(length(activity('New files').output.value), 0)"
                  type  = "Expression"
                }
                ifTrueActivities = [
                  {
                    name = "Write watermark"
                    type = "WebActivity"
                    typeProperties = {
                      method = "PUT"
                      url    = "https://${var.ext_stage_account_name}.blob.core.windows.net/${var.ingest_container_name}/control/watermark.json"
                      connectVia = {
                        referenceName = var.names.shir_ir
                        type          = "IntegrationRuntimeReference"
                      }
                      headers = {
                        "Content-Type"   = "application/json"
                        "x-ms-blob-type" = "BlockBlob"
                        "x-ms-version"   = "2021-08-06"
                      }
                      body = {
                        value = "@concat('{\"filename\":\"', last(activity('New files').output.value).filename, '\"}')"
                        type  = "Expression"
                      }
                      authentication = {
                        type     = "MSI"
                        resource = "https://storage.azure.com/"
                      }
                    }
                  },
                ]
              }
            },
          ]
        }
      })
    }
    trigger = {
      file = "trigger/tr_knmi_open_data.json"
      content = jsonencode({
        name = "tr_knmi_open_data"
        type = "Microsoft.DataFactory/factories/triggers"
        properties = {
          runtimeState = "Started"
          pipelines = [{
            pipelineReference = {
              referenceName = "pl_knmi_open_data"
              type          = "PipelineReference"
            }
          }]
          type = "ScheduleTrigger"
          typeProperties = {
            recurrence = {
              frequency = "Minute"
              interval  = local.open_data.schedule_minutes
              startTime = "2026-01-01T00:00:00Z"
              timeZone  = "UTC"
            }
          }
        }
      })
    }
  } : {}
}
resource "azurerm_key_vault_secret" "open_data_api_key" {
  count        = local.open_data_enabled && var.open_data_api_key != "" ? 1 : 0
  name         = local.open_data.api_key_secret_name
  value        = var.open_data_api_key
  key_vault_id = azurerm_key_vault.this.id
  depends_on   = [azurerm_role_assignment.owner_app]
}
resource "azuredevops_git_repository_file" "open_data" {
  for_each            = local.open_data_files
  repository_id       = var.devops.repository_id
  file                = each.value.file
  content             = each.value.content
  branch              = "refs/heads/develop"
  commit_message      = "Seed KNMI Open Data ${each.value.file}"
  overwrite_on_create = true
  depends_on          = [module.adf]
  lifecycle {
    ignore_changes = [commit_message]
    precondition {
      condition     = !local.open_data_enabled || try(var.open_data.provider, "") == "knmi"
      error_message = "open_data.provider must be knmi."
    }
  }
}
resource "snowflake_schema" "source" {
  for_each            = local.open_data_ids
  database            = upper(var.dataset_key)
  name                = "SOURCE"
  comment             = "Source data landing schema"
  is_transient        = "false"
  with_managed_access = "false"
  provider            = snowflake.sysadmin
}
resource "snowflake_grant_privileges_to_account_role" "source_database_transform" {
  for_each          = local.open_data_ids
  account_role_name = upper("${var.dataset_key}_transform")
  privileges        = ["USAGE"]
  on_account_object {
    object_type = "DATABASE"
    object_name = upper(var.dataset_key)
  }
  provider = snowflake.sysadmin
}
resource "snowflake_grant_privileges_to_account_role" "source_schema_ingest" {
  for_each          = local.open_data_ids
  account_role_name = upper("${var.dataset_key}_ingest")
  privileges        = ["USAGE"]
  on_schema {
    schema_name = snowflake_schema.source[each.key].fully_qualified_name
  }
  provider = snowflake.sysadmin
}
resource "snowflake_grant_privileges_to_account_role" "source_schema_transform" {
  for_each          = local.open_data_ids
  account_role_name = upper("${var.dataset_key}_transform")
  privileges        = ["USAGE"]
  on_schema {
    schema_name = snowflake_schema.source[each.key].fully_qualified_name
  }
  provider = snowflake.sysadmin
}
resource "snowflake_file_format_parquet" "observations" {
  for_each         = local.open_data_ids
  database         = snowflake_schema.source[each.key].database
  schema           = snowflake_schema.source[each.key].name
  name             = "FF_PARQUET"
  compression      = "AUTO"
  binary_as_text   = "true"
  use_logical_type = "true"
  comment          = "Parquet written by the KNMI NetCDF decoder."
  provider         = snowflake.sysadmin
}
resource "snowflake_stage_external_azure" "parquet" {
  for_each            = local.open_data_ids
  database            = snowflake_schema.source[each.key].database
  schema              = snowflake_schema.source[each.key].name
  name                = "STG_PARQUET"
  url                 = "azure://${var.ext_stage_account_name}.blob.core.windows.net/${var.ingest_container_name}/parquet/${local.open_data.dataset_name}/"
  storage_integration = var.storage_integration_name
  comment             = "Parquet prefix only, so raw NetCDF notifications do not match this stage."
  provider            = snowflake.sysadmin
}
resource "snowflake_table" "observations" {
  for_each = local.open_data_ids
  database = snowflake_schema.source[each.key].database
  schema   = snowflake_schema.source[each.key].name
  name     = "OBSERVATIONS"
  comment  = "Narrow KNMI observations: one row per station, time, and variable."
  column {
    name = "SOURCE_FILE"
    type = "VARCHAR"
  }
  column {
    name = "DATASET_NAME"
    type = "VARCHAR"
  }
  column {
    name = "DATASET_VERSION"
    type = "VARCHAR"
  }
  column {
    name = "OBSERVED_AT"
    type = "TIMESTAMP_NTZ"
  }
  column {
    name = "STATION_ID"
    type = "VARCHAR"
  }
  column {
    name = "LATITUDE"
    type = "FLOAT"
  }
  column {
    name = "LONGITUDE"
    type = "FLOAT"
  }
  column {
    name = "VARIABLE"
    type = "VARCHAR"
  }
  column {
    name = "VALUE"
    type = "FLOAT"
  }
  column {
    name = "UNIT"
    type = "VARCHAR"
  }
  provider = snowflake.sysadmin
}
resource "snowflake_grant_privileges_to_account_role" "observations_transform_select" {
  for_each          = local.open_data_ids
  account_role_name = upper("${var.dataset_key}_transform")
  privileges        = ["SELECT"]
  on_schema_object {
    object_type = "TABLE"
    object_name = snowflake_table.observations[each.key].fully_qualified_name
  }
  provider = snowflake.sysadmin
}
resource "snowflake_pipe" "observations" {
  for_each       = local.open_data_ids
  database       = snowflake_schema.source[each.key].database
  schema         = snowflake_schema.source[each.key].name
  name           = "PIPE_PARQUET"
  auto_ingest    = true
  integration    = var.notification_integration_name
  comment        = "Load parquet objects from the KNMI decoder. Raw NetCDF stays outside this stage."
  copy_statement = <<-EOT
    COPY INTO ${snowflake_table.observations[each.key].fully_qualified_name}
    FROM (
      SELECT
        $1:source_file::VARCHAR,
        $1:dataset_name::VARCHAR,
        $1:dataset_version::VARCHAR,
        $1:observed_at::TIMESTAMP_NTZ,
        $1:station_id::VARCHAR,
        $1:latitude::FLOAT,
        $1:longitude::FLOAT,
        $1:variable::VARCHAR,
        $1:value::FLOAT,
        $1:unit::VARCHAR
      FROM @${snowflake_stage_external_azure.parquet[each.key].fully_qualified_name}
    )
    FILE_FORMAT = (FORMAT_NAME = ${snowflake_file_format_parquet.observations[each.key].fully_qualified_name})
    PATTERN = '.*\.parquet'
  EOT
  provider       = snowflake.sysadmin
  lifecycle {
    replace_triggered_by = [
      snowflake_stage_external_azure.parquet[each.key].url,
      snowflake_stage_external_azure.parquet[each.key].storage_integration,
    ]
  }
}
