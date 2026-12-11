# API Gateway REST (payload 1.0) con rutas explícitas. Una REST API, y no HTTP API, porque admite
# throttling de stage y Web ACL de WAF.

resource "aws_api_gateway_rest_api" "this" {
  name = "${var.name}-api"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

# Árbol de recursos. API Gateway exige un recurso por segmento y cada uno referencia a su padre;
# como un for_each no puede referirse a sí mismo, se crea un nivel por profundidad (hasta 6).
locals {
  route_paths = [for r in var.routes : trimprefix(r, "/")]
  all_paths = distinct(flatten([
    for p in local.route_paths : [
      for i in range(1, length(split("/", p)) + 1) : join("/", slice(split("/", p), 0, i))
    ]
  ]))
  depth  = { for p in local.all_paths : p => length(split("/", p)) }
  parent = { for p in local.all_paths : p => join("/", slice(split("/", p), 0, local.depth[p] - 1)) }
  part   = { for p in local.all_paths : p => element(split("/", p), local.depth[p] - 1) }
  level  = { for d in range(1, 7) : d => toset([for p in local.all_paths : p if local.depth[p] == d]) }

  resource_ids = merge(
    { for p, r in aws_api_gateway_resource.level1 : p => r.id },
    { for p, r in aws_api_gateway_resource.level2 : p => r.id },
    { for p, r in aws_api_gateway_resource.level3 : p => r.id },
    { for p, r in aws_api_gateway_resource.level4 : p => r.id },
    { for p, r in aws_api_gateway_resource.level5 : p => r.id },
    { for p, r in aws_api_gateway_resource.level6 : p => r.id },
  )
}

resource "aws_api_gateway_resource" "level1" {
  for_each    = local.level[1]
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_rest_api.this.root_resource_id
  path_part   = local.part[each.key]
}

resource "aws_api_gateway_resource" "level2" {
  for_each    = local.level[2]
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_resource.level1[local.parent[each.key]].id
  path_part   = local.part[each.key]
}

resource "aws_api_gateway_resource" "level3" {
  for_each    = local.level[3]
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_resource.level2[local.parent[each.key]].id
  path_part   = local.part[each.key]
}

resource "aws_api_gateway_resource" "level4" {
  for_each    = local.level[4]
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_resource.level3[local.parent[each.key]].id
  path_part   = local.part[each.key]
}

resource "aws_api_gateway_resource" "level5" {
  for_each    = local.level[5]
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_resource.level4[local.parent[each.key]].id
  path_part   = local.part[each.key]
}

resource "aws_api_gateway_resource" "level6" {
  for_each    = local.level[6]
  rest_api_id = aws_api_gateway_rest_api.this.id
  parent_id   = aws_api_gateway_resource.level5[local.parent[each.key]].id
  path_part   = local.part[each.key]
}

resource "aws_api_gateway_method" "route" {
  for_each      = toset(local.route_paths)
  rest_api_id   = aws_api_gateway_rest_api.this.id
  resource_id   = local.resource_ids[each.key]
  http_method   = "ANY"
  authorization = "NONE"
}

resource "aws_api_gateway_integration" "route" {
  for_each                = aws_api_gateway_method.route
  rest_api_id             = aws_api_gateway_rest_api.this.id
  resource_id             = each.value.resource_id
  http_method             = each.value.http_method
  type                    = "AWS_PROXY"
  integration_http_method = "POST"
  uri                     = aws_lambda_alias.live.invoke_arn
  passthrough_behavior    = "WHEN_NO_MATCH"
  timeout_milliseconds    = 29000
}

# Un cambio en las rutas no se publica hasta crear un deployment nuevo: los triggers lo fuerzan.
resource "aws_api_gateway_deployment" "this" {
  rest_api_id = aws_api_gateway_rest_api.this.id

  triggers = {
    redeployment = sha1(jsonencode([
      local.resource_ids,
      [for k, m in aws_api_gateway_method.route : [k, m.id, m.authorization]],
      [for k, i in aws_api_gateway_integration.route : [k, i.id, i.uri, i.timeout_milliseconds]],
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cloudwatch_log_group" "access" {
  name              = "/aws/apigateway/${aws_api_gateway_rest_api.this.name}/${var.stage_name}"
  retention_in_days = var.log_retention_days
}

# Requiere que la cuenta tenga configurado el rol de CloudWatch de API Gateway
# (aws_api_gateway_account): es de cuenta, así que vive en la capa de plataforma.
resource "aws_api_gateway_stage" "this" {
  rest_api_id   = aws_api_gateway_rest_api.this.id
  deployment_id = aws_api_gateway_deployment.this.id
  stage_name    = var.stage_name

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.access.arn
    format          = var.access_log_format
  }
}

resource "aws_api_gateway_method_settings" "all" {
  rest_api_id = aws_api_gateway_rest_api.this.id
  stage_name  = aws_api_gateway_stage.this.stage_name
  method_path = "*/*"

  settings {
    throttling_rate_limit  = var.throttling.rate_limit
    throttling_burst_limit = var.throttling.burst_limit
    metrics_enabled        = false
    data_trace_enabled     = false
  }
}
