# Función, alias y permiso de invocación. Frontera con el despliegue: Terraform gestiona la
# configuración; el código, las versiones publicadas y a cuál apunta el alias los gestiona el
# pipeline. Por eso se ignoran: si no, cada release haría que `plan` mostrara diferencias.

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.name}"
  retention_in_days = var.log_retention_days
}

resource "aws_lambda_function" "this" {
  function_name = var.name
  description   = var.description
  role          = var.role_arn
  handler       = var.handler
  runtime       = var.runtime
  architectures = [var.architecture]
  memory_size   = var.memory_mb
  timeout       = var.timeout_s

  reserved_concurrent_executions = var.reserved_concurrency

  s3_bucket = var.initial_package.s3_bucket
  s3_key    = var.initial_package.s3_key

  # Solo en versiones publicadas: el alias debe apuntar a una versión, nunca a $LATEST.
  snap_start {
    apply_on = "PublishedVersions"
  }

  dynamic "vpc_config" {
    for_each = length(var.subnet_ids) > 0 ? [1] : []
    content {
      subnet_ids         = var.subnet_ids
      security_group_ids = var.security_group_ids
    }
  }

  dynamic "environment" {
    for_each = length(var.environment) + length(var.secret_environment) > 0 ? [1] : []
    content {
      variables = merge(var.environment, var.secret_environment)
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.lambda.name
  }

  lifecycle {
    ignore_changes = [s3_bucket, s3_key, s3_object_version, filename, source_code_hash, publish]
  }
}

resource "aws_lambda_alias" "live" {
  name             = var.alias_name
  description      = var.alias_description
  function_name    = aws_lambda_function.this.function_name
  function_version = "$LATEST" # solo al crear: el primer despliegue lo mueve a una versión publicada

  lifecycle {
    ignore_changes = [function_version, routing_config]
  }
}

resource "aws_lambda_permission" "api_gateway" {
  statement_id  = "apigateway-${aws_api_gateway_rest_api.this.name}"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.this.function_name
  qualifier     = aws_lambda_alias.live.name
  principal     = "apigateway.amazonaws.com"
  # Cualquier stage, método y ruta de esta API: añadir rutas no exige tocar el permiso.
  source_arn = "${aws_api_gateway_rest_api.this.execution_arn}/*/*/*"
}
