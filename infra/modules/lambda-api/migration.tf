resource "aws_cloudwatch_log_group" "migration" {
  count             = var.migration == null ? 0 : 1
  name              = "/aws/lambda/${var.name}-migrate"
  retention_in_days = var.log_retention_days
}

# Sin SnapStart, sin alias y sin API Gateway: solo la invoca el despliegue.
resource "aws_lambda_function" "migration" {
  count         = var.migration == null ? 0 : 1
  function_name = "${var.name}-migrate"
  description   = "Aplica las migraciones de Flyway; la invoca el despliegue antes de publicar la API"
  role          = var.role_arn
  handler       = var.migration.handler
  runtime       = var.runtime
  architectures = [var.architecture]
  memory_size   = var.migration.memory_mb
  timeout       = var.migration.timeout_s

  # Dos despliegues simultáneos no deben migrar a la vez (Flyway bloquea, pero mejor no competir).
  reserved_concurrent_executions = 1

  s3_bucket = var.initial_package.s3_bucket
  s3_key    = var.initial_package.s3_key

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
    log_group  = aws_cloudwatch_log_group.migration[0].name
  }

  lifecycle {
    ignore_changes = [s3_bucket, s3_key, s3_object_version, filename, source_code_hash, publish]
  }
}
