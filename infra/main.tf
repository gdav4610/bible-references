# bible-references sobre Lambda: función, API Gateway, WAF regional y alarmas.
# Módulo copiado de la plantilla new-microservice (infra/modules/lambda-api).
#
# Adopción de lo creado a mano: imports.tf. Lo común de la cuenta (bucket de artefactos, OIDC de
# GitHub, topic de alarmas) sale de la capa de plataforma (proyectos_codigo/aws-platform).
# Fuera de aquí, de momento: rol de la Lambda, VPC y SG, RDS, CloudFront y su WAF, schedules.

terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    bucket       = "gdav-tfstate-274869222183"
    key          = "bible-references/terraform.tfstate"
    region       = "mx-central-1"
    encrypt      = true
    use_lockfile = true
  }
}

data "terraform_remote_state" "platform" {
  backend = "s3"
  config = {
    bucket = "gdav-tfstate-274869222183"
    key    = "platform/terraform.tfstate"
    region = "mx-central-1"
  }
}

locals {
  platform = data.terraform_remote_state.platform.outputs
}

provider "aws" {
  region = "mx-central-1"
}

module "api" {
  source = "./modules/lambda-api"

  name        = "bible-references"
  description = "API de bible-references sobre Lambda (migracion C2)"
  role_arn    = "arn:aws:iam::274869222183:role/bible-references-lambda-role"
  handler     = "com.gdav.bible.bible_references.StreamLambdaHandler::handleRequest"
  memory_mb   = 2048
  timeout_s   = 30

  # 12 × pool de 3 = 36 conexiones a RDS como máximo.
  reserved_concurrency = 12

  subnet_ids         = ["subnet-05d58e02a68c1526d", "subnet-0d422b51e4fa87fcd"]
  security_group_ids = ["sg-0127ad7198071deec"]

  environment = {
    SPRING_DATASOURCE_URL                      = "jdbc:postgresql://database-2.c1ggwasugrmo.mx-central-1.rds.amazonaws.com:5432/bible_db?currentSchema=bible_schema"
    SPRING_DATASOURCE_USERNAME                 = "postgres"
    SPRING_DATASOURCE_HIKARI_MAXIMUM_POOL_SIZE = "3"
    SPRING_DATASOURCE_HIKARI_MINIMUM_IDLE      = "1"
    APP_FRONTEND_ORIGIN                        = "https://escrituraclave.com,https://www.escrituraclave.com"
  }
  # SPRING_DATASOURCE_PASSWORD y ORIGIN_VERIFY_SECRET: SecureString en SSM (ver locals).
  secret_environment = local.secret_environment

  # Solo se usa si hubiera que crear la función desde cero; el código lo publica el despliegue.
  initial_package = {
    s3_bucket = "sin-uso-funcion-adoptada"
    s3_key    = "bible-references-lambda.jar"
  }

  alias_description = "Version servida a traves de CloudFront"

  routes = [
    "/api/bible/chapter/{idBook}/{chapter}",
    "/api/bible/search",
    "/api/strongs/{strongCode}/stats",
    "/api/strongs/{strongCode}/details",
  ]

  waf = {
    description       = "Rate limiting por IP sobre el stage prod de bible-references-api - entrada directa al backend no cubierta por el WAF de CloudFront"
    rate_limit_per_ip = 500
  }

  alarm_topic_arn = local.platform.alarm_topic_arn
  alarms = {
    "5xx" = {
      metric_name         = "5XXError"
      description         = "Cualquier 5xx del stage prod. A diferencia de los 4xx, un 5xx no lo causa un escaner: es la aplicacion o la integracion."
      statistic           = "Sum"
      period_s            = 300
      evaluation_periods  = 1
      threshold           = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      notify_ok           = true
    }
    "count-alto" = {
      metric_name         = "Count"
      description         = "Volumen anomalo en el stage. Umbral subido de 150 a 500 el 2026-09-01"
      statistic           = "Sum"
      period_s            = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      threshold           = 500
      comparison_operator = "GreaterThanThreshold"
    }
    "latencia-alta" = {
      metric_name         = "IntegrationLatency"
      description         = "p95 de IntegrationLatency por encima de 3 s en dos ventanas de 15 min. Mide solo peticiones que llegan a la funcion: excluye keep-warm y los rechazos de API Gateway."
      extended_statistic  = "p95"
      period_s            = 900
      evaluation_periods  = 2
      datapoints_to_alarm = 2
      threshold           = 3000
      comparison_operator = "GreaterThanThreshold"
    }
  }

  # Sin función de migración: el esquema cambia con scripts de docs/sql aplicados a mano.
  migration = null

  github_deploy = {
    oidc_provider_arn = local.platform.github_oidc_provider_arn
    repository        = "gdav4610/bible-references"
    environment       = "production"
    artifacts_bucket  = local.platform.artifacts_bucket
  }
}

# Los secretos viven en SSM Parameter Store, creados a mano (nunca en el código ni en GitHub):
#   aws ssm put-parameter --type SecureString --name /bible-references/lambda/<VARIABLE> --value ...
# Así plan y apply funcionan igual en local y en GitHub Actions. Rotar = cambiar el parámetro y
# hacer apply. Siguen acabando en el state (variables de entorno de la Lambda): ver
# docs/wiki/github-actions-y-terraform.md.
locals {
  secret_names = ["SPRING_DATASOURCE_PASSWORD", "ORIGIN_VERIFY_SECRET"]
  secret_environment = {
    for k in local.secret_names : k => data.aws_ssm_parameter.secret[k].value
  }
}

data "aws_ssm_parameter" "secret" {
  for_each        = toset(local.secret_names)
  name            = "/bible-references/lambda/${each.key}"
  with_decryption = true
}

output "invoke_url" {
  value = module.api.invoke_url
}

output "deploy_role_arn" {
  description = "Variable AWS_DEPLOY_ROLE_ARN del environment production en GitHub."
  value       = module.api.deploy_role_arn
}
