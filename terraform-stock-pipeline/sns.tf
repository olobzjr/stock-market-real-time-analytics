resource "aws_sns_topic" "alerts" {
  name = "${local.name}-trend-alerts"

  tags = {
    Project = local.name
  }
}

resource "aws_sns_topic_subscription" "email_alert" {
  count = var.alert_email != "" ? 1 : 0

  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}
