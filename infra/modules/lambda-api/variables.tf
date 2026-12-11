variable "name" {
  description = "Nombre de la función. Los demás recursos derivan de él: <name>-api, <name>-api-acl..."
  type        = string
}

variable "description" {
  description = "Descripción de la función (la de cada versión la pone el despliegue)."
  type        = string
  default     = ""
}

# --- Función -------------------------------------------------------------------------------------

variable "role_arn" {
  description = "Rol de ejecución. Vive en la capa de plataforma o en el servicio, no en este módulo."
  type        = string
}

variable "handler" {
  description = "Por ejemplo com.gdav.orders.StreamLambdaHandler::handleRequest."
  type        = string
}

variable "runtime" {
  type    = string
  default = "java25"
}

variable "architecture" {
  type    = string
  default = "x86_64"
}

variable "memory_mb" {
  description = "Con 2048 MB la CPU deja de ser el cuello de botella del arranque de Spring."
  type        = number
  default     = 2048
}

variable "timeout_s" {
  description = "Por debajo de los 29 s de la integración de API Gateway."
  type        = number
  default     = 28

  validation {
    condition     = var.timeout_s <= 30
    error_message = "Más de 30 s no sirve: API Gateway corta a los 29."
  }
}

variable "reserved_concurrency" {
  description = "Techo de gasto y de conexiones a la base: concurrencia × pool de Hikari."
  type        = number
}

variable "subnet_ids" {
  description = "Subredes privadas (salidas de la capa de plataforma). Vacío: fuera de VPC."
  type        = list(string)
  default     = []
}

variable "security_group_ids" {
  type    = list(string)
  default = []
}

variable "environment" {
  description = "Variables de entorno sin secretos. Van en claro en el .tf."
  type        = map(string)
  default     = {}
}

variable "secret_environment" {
  description = "Variables con secretos: pasarlas desde un *.tfvars no versionado. Acaban en el state: backend cifrado."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "initial_package" {
  description = <<-EOT
    JAR con el que se crea la función. Después Terraform lo ignora: el código lo publica el
    despliegue (publish-version y mover el alias), no `terraform apply`.
  EOT
  type = object({
    s3_bucket = string
    s3_key    = string
  })
}

variable "alias_name" {
  type    = string
  default = "live"
}

variable "alias_description" {
  type    = string
  default = "Versión servida por API Gateway"
}

variable "log_retention_days" {
  description = "Para los logs de la función y los de acceso de API Gateway."
  type        = number
  default     = 14
}

# --- API Gateway ---------------------------------------------------------------------------------

variable "routes" {
  description = <<-EOT
    Rutas que llegan a la función, una por endpoint, p. ej. "/api/v1/products/{id}". Sin
    comodín: cualquier otra ruta la rechaza API Gateway sin invocar (y sin facturar) la función.
    Todo endpoint nuevo del código se añade aquí.
  EOT
  type        = list(string)

  validation {
    condition = alltrue([for r in var.routes :
      startswith(r, "/") && !endswith(r, "/") && length(split("/", trimprefix(r, "/"))) <= 6 && !strcontains(r, "{proxy+}")
    ])
    error_message = "Cada ruta empieza por /, no acaba en /, tiene como mucho 6 segmentos y no usa {proxy+}."
  }
}

variable "stage_name" {
  type    = string
  default = "prod"
}

variable "throttling" {
  description = "Límite global del stage: por encima responde 429 sin invocar la función."
  type = object({
    rate_limit  = number
    burst_limit = number
  })
  default = { rate_limit = 10, burst_limit = 20 }
}

variable "access_log_format" {
  type    = string
  default = "{\"requestId\":\"$context.requestId\",\"ip\":\"$context.identity.sourceIp\",\"agente\":\"$context.identity.userAgent\",\"hora\":\"$context.requestTime\",\"metodo\":\"$context.httpMethod\",\"ruta\":\"$context.path\",\"recurso\":\"$context.resourcePath\",\"estado\":\"$context.status\",\"integracion\":\"$context.integration.status\",\"latencia\":\"$context.responseLatency\",\"latenciaIntegracion\":\"$context.integrationLatency\",\"bytes\":\"$context.responseLength\",\"error\":\"$context.error.message\"}"
}

# --- WAF regional --------------------------------------------------------------------------------

variable "waf" {
  description = <<-EOT
    Web ACL del stage (~6 USD/mes). La URL de API Gateway es pública: esto limita a quien la llama
    directamente, sin pasar por el CDN. rate_limit_per_ip cuenta por ventana de 5 min y, detrás de
    CloudFront, agrega por IP del edge: no apretarlo como si fuera por usuario.
  EOT
  type = object({
    enabled           = optional(bool, true)
    description       = optional(string, "Límite por IP sobre el stage: entrada directa al backend, sin pasar por el CDN")
    rate_limit_per_ip = optional(number, 500)
  })
  default = {}
}

# --- Alarmas -------------------------------------------------------------------------------------

variable "alarm_topic_arn" {
  description = "Topic SNS de la misma región. null: sin alarmas."
  type        = string
  default     = null
}

variable "alarms" {
  description = "Alarmas sobre métricas del stage (AWS/ApiGateway). La clave forma el nombre: <name>-api-<clave>."
  type = map(object({
    metric_name         = string
    description         = string
    statistic           = optional(string)
    extended_statistic  = optional(string)
    period_s            = number
    evaluation_periods  = number
    datapoints_to_alarm = optional(number)
    threshold           = number
    comparison_operator = string
    notify_ok           = optional(bool, false)
  }))
  default = {
    "5xx" = {
      metric_name         = "5XXError"
      description         = "Cualquier 5xx del stage: lo causa la aplicación o la integración, no un escáner."
      statistic           = "Sum"
      period_s            = 300
      evaluation_periods  = 1
      threshold           = 1
      comparison_operator = "GreaterThanOrEqualToThreshold"
      notify_ok           = true
    }
    "count-alto" = {
      metric_name         = "Count"
      description         = "Volumen anómalo en el stage."
      statistic           = "Sum"
      period_s            = 300
      evaluation_periods  = 1
      datapoints_to_alarm = 1
      threshold           = 500
      comparison_operator = "GreaterThanThreshold"
    }
    "latencia-alta" = {
      metric_name         = "IntegrationLatency"
      description         = "p95 de IntegrationLatency por encima de 3 s en dos ventanas de 15 min."
      extended_statistic  = "p95"
      period_s            = 900
      evaluation_periods  = 2
      datapoints_to_alarm = 2
      threshold           = 3000
      comparison_operator = "GreaterThanThreshold"
    }
  }
}

# --- Migraciones ---------------------------------------------------------------------------------

variable "migration" {
  description = <<-EOT
    Función que aplica Flyway en el despliegue (MigrationHandler): misma VPC, rol y variables que la
    API. null: el servicio no migra desde el despliegue (p. ej. scripts aplicados a mano).
  EOT
  type = object({
    handler   = string
    memory_mb = optional(number, 1024)
    timeout_s = optional(number, 300)
  })
  default = null
}

# --- Despliegue desde GitHub Actions -------------------------------------------------------------

variable "github_deploy" {
  description = <<-EOT
    Rol que asume el workflow de despliegue por OIDC, sin claves permanentes. Solo lo puede asumir
    `repository` desde el environment indicado. oidc_provider_arn sale de la capa de plataforma.
    artifacts_bucket: donde el workflow sube el JAR (prefijo = nombre del servicio). null: sin rol.
  EOT
  type = object({
    oidc_provider_arn = string
    repository        = string # owner/repo
    environment       = optional(string, "production")
    artifacts_bucket  = string
  })
  default = null
}
