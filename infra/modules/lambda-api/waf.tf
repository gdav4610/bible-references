resource "aws_wafv2_web_acl" "api" {
  count       = var.waf.enabled ? 1 : 0
  name        = "${aws_api_gateway_rest_api.this.name}-acl"
  description = var.waf.description
  scope       = "REGIONAL"

  default_action {
    allow {}
  }

  rule {
    name     = "RateLimitPorIP"
    priority = 0

    action {
      block {}
    }

    statement {
      rate_based_statement {
        limit                 = var.waf.rate_limit_per_ip
        evaluation_window_sec = 300 # la única ventana que admite el plan sin suscripción
        aggregate_key_type    = "IP"
      }
    }

    visibility_config {
      sampled_requests_enabled   = true
      cloudwatch_metrics_enabled = true
      metric_name                = "RateLimitPorIP"
    }
  }

  visibility_config {
    sampled_requests_enabled   = true
    cloudwatch_metrics_enabled = true
    metric_name                = "${aws_api_gateway_rest_api.this.name}-acl"
  }
}

resource "aws_wafv2_web_acl_association" "stage" {
  count        = var.waf.enabled ? 1 : 0
  resource_arn = aws_api_gateway_stage.this.arn
  web_acl_arn  = aws_wafv2_web_acl.api[0].arn
}
