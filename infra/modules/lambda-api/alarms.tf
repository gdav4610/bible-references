resource "aws_cloudwatch_metric_alarm" "api" {
  for_each = var.alarm_topic_arn == null ? {} : var.alarms

  alarm_name          = "${aws_api_gateway_rest_api.this.name}-${each.key}"
  alarm_description   = each.value.description
  namespace           = "AWS/ApiGateway"
  metric_name         = each.value.metric_name
  statistic           = each.value.statistic
  extended_statistic  = each.value.extended_statistic
  period              = each.value.period_s
  evaluation_periods  = each.value.evaluation_periods
  datapoints_to_alarm = each.value.datapoints_to_alarm
  threshold           = each.value.threshold
  comparison_operator = each.value.comparison_operator
  # El tráfico puede ser tan escaso que haya ventanas sin datos: no son una avería.
  treat_missing_data = "notBreaching"

  dimensions = {
    ApiName = aws_api_gateway_rest_api.this.name
    Stage   = aws_api_gateway_stage.this.stage_name
  }

  alarm_actions = [var.alarm_topic_arn]
  ok_actions    = each.value.notify_ok ? [var.alarm_topic_arn] : []
}
