# Adopción de lo creado a mano (2026-08). Tras el primer apply con state remoto, estos bloques
# no hacen nada y pueden borrarse.
locals {
  api = "m9zcdngc1m"
}

import {
  to = module.api.aws_cloudwatch_log_group.lambda
  id = "/aws/lambda/bible-references"
}
import {
  to = module.api.aws_lambda_function.this
  id = "bible-references"
}
import {
  to = module.api.aws_lambda_alias.live
  id = "bible-references/live"
}
import {
  to = module.api.aws_lambda_permission.api_gateway
  id = "bible-references:live/apigateway-bible-references-api"
}
import {
  to = module.api.aws_api_gateway_rest_api.this
  id = local.api
}

# Árbol de recursos: id de cada nodo en get-resources.
import {
  for_each = { "api" = "npmwjb" }
  to       = module.api.aws_api_gateway_resource.level1[each.key]
  id       = "${local.api}/${each.value}"
}
import {
  for_each = { "api/bible" = "g8oo6q", "api/strongs" = "xlq8en" }
  to       = module.api.aws_api_gateway_resource.level2[each.key]
  id       = "${local.api}/${each.value}"
}
import {
  for_each = { "api/bible/chapter" = "r79quj", "api/bible/search" = "58h61g", "api/strongs/{strongCode}" = "4zc085" }
  to       = module.api.aws_api_gateway_resource.level3[each.key]
  id       = "${local.api}/${each.value}"
}
import {
  for_each = {
    "api/bible/chapter/{idBook}"       = "ac80gi"
    "api/strongs/{strongCode}/stats"   = "2q65k4"
    "api/strongs/{strongCode}/details" = "fd02xs"
  }
  to = module.api.aws_api_gateway_resource.level4[each.key]
  id = "${local.api}/${each.value}"
}
import {
  for_each = { "api/bible/chapter/{idBook}/{chapter}" = "hjc2ly" }
  to       = module.api.aws_api_gateway_resource.level5[each.key]
  id       = "${local.api}/${each.value}"
}

locals {
  route_resources = {
    "api/bible/chapter/{idBook}/{chapter}" = "hjc2ly"
    "api/bible/search"                     = "58h61g"
    "api/strongs/{strongCode}/stats"       = "2q65k4"
    "api/strongs/{strongCode}/details"     = "fd02xs"
  }
}
import {
  for_each = local.route_resources
  to       = module.api.aws_api_gateway_method.route[each.key]
  id       = "${local.api}/${each.value}/ANY"
}
import {
  for_each = local.route_resources
  to       = module.api.aws_api_gateway_integration.route[each.key]
  id       = "${local.api}/${each.value}/ANY"
}

import {
  to = module.api.aws_api_gateway_deployment.this
  id = "${local.api}/4p6eyj"
}
import {
  to = module.api.aws_cloudwatch_log_group.access
  id = "/aws/apigateway/bible-references-api/prod"
}
import {
  to = module.api.aws_api_gateway_stage.this
  id = "${local.api}/prod"
}
import {
  to = module.api.aws_api_gateway_method_settings.all
  id = "${local.api}/prod/*/*"
}
import {
  to = module.api.aws_wafv2_web_acl.api[0]
  id = "0214d03b-9b9e-4c1e-8072-575b95d3cb48/bible-references-api-acl/REGIONAL"
}
import {
  to = module.api.aws_wafv2_web_acl_association.stage[0]
  id = "arn:aws:wafv2:mx-central-1:274869222183:regional/webacl/bible-references-api-acl/0214d03b-9b9e-4c1e-8072-575b95d3cb48,arn:aws:apigateway:mx-central-1::/restapis/m9zcdngc1m/stages/prod"
}
import {
  for_each = toset(["5xx", "count-alto", "latencia-alta"])
  to       = module.api.aws_cloudwatch_metric_alarm.api[each.key]
  id       = "bible-references-api-${each.key}"
}
