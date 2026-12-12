# Monthly cost budget with email alerts.
#
# include_credit = false is important: by default AWS subtracts promotional
# credits, so "cost" stays $0 while your $100 credit is being burned and the
# alerts would never fire. With credits excluded, alerts track real usage.

resource "aws_budgets_budget" "monthly" {
  name         = "softwareail-monthly"
  budget_type  = "COST"
  limit_amount = tostring(var.monthly_budget_usd)
  limit_unit   = "USD"
  time_unit    = "MONTHLY"

  cost_types {
    include_credit = false
    include_refund = false
  }

  # One alert per threshold, based on ACTUAL spend.
  dynamic "notification" {
    for_each = var.budget_alert_thresholds_usd
    content {
      comparison_operator        = "GREATER_THAN"
      threshold                  = notification.value
      threshold_type             = "ABSOLUTE_VALUE"
      notification_type          = "ACTUAL"
      subscriber_email_addresses = [var.budget_alert_email]
    }
  }

  # Early warning: AWS forecasts you will exceed the full budget this month.
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "FORECASTED"
    subscriber_email_addresses = [var.budget_alert_email]
  }
}
