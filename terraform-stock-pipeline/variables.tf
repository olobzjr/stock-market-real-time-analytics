variable "project_name" {
  type        = string
  default     = "stock-analytics"
  description = "Prefix used to name all resources in this stack."
}

variable "aws_region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region to deploy into."
}

variable "kinesis_shard_count" {
  type        = number
  default     = 1
  description = "Number of shards for the Kinesis Data Stream."
}

variable "kinesis_retention_hours" {
  type        = number
  default     = 24
  description = "How long records stay in the Kinesis stream (hours)."
}

variable "price_change_threshold" {
  type        = number
  default     = 5
  description = "Percentage price move (absolute value) that triggers an SNS alert."
}

variable "alert_email" {
  type        = string
  default     = ""
  description = "Optional email address to subscribe to stock trend alerts. Leave blank to skip."
}

variable "lambda_batch_size" {
  type        = number
  default     = 100
  description = "Max number of Kinesis records passed to Lambda per invocation."
}

variable "log_retention_days" {
  type        = number
  default     = 14
  description = "CloudWatch Logs retention period for the Lambda function."
}

variable "moving_average_window" {
  type        = number
  default     = 20
  description = "Number of most-recent ticks per symbol used to compute the moving average in DynamoDB."
}
