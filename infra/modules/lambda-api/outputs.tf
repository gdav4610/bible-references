output "function_name" {
  value = aws_lambda_function.this.function_name
}

output "alias_arn" {
  value = aws_lambda_alias.live.arn
}

output "rest_api_id" {
  value = aws_api_gateway_rest_api.this.id
}

output "invoke_url" {
  description = "URL directa del stage: el CDN apunta aquí (origen), los usuarios no."
  value       = aws_api_gateway_stage.this.invoke_url
}

output "web_acl_arn" {
  value = var.waf.enabled ? aws_wafv2_web_acl.api[0].arn : null
}

output "migration_function_name" {
  value = var.migration == null ? null : aws_lambda_function.migration[0].function_name
}

output "deploy_role_arn" {
  description = "Para la variable AWS_DEPLOY_ROLE_ARN del environment de GitHub."
  value       = var.github_deploy == null ? null : aws_iam_role.deploy[0].arn
}
