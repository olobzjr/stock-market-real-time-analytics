data "archive_file" "stream_processor_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda/index.py"
  output_path = "${path.module}/stream_processor.zip"
}

resource "aws_cloudwatch_log_group" "stream_processor" {
  name              = "/aws/lambda/${local.name}-stream-processor"
  retention_in_days = var.log_retention_days

  tags = {
    Project = local.name
  }
}

resource "aws_lambda_function" "stream_processor" {
  function_name = "${local.name}-stream-processor"
  runtime       = "python3.12"
  handler       = "index.handler"
  role          = aws_iam_role.lambda_exec.arn
  timeout       = 60
  memory_size   = 256

  filename         = data.archive_file.stream_processor_zip.output_path
  source_code_hash = data.archive_file.stream_processor_zip.output_base64sha256

  environment {
    variables = {
      RAW_BUCKET             = aws_s3_bucket.raw_data.bucket
      SNS_TOPIC_ARN          = aws_sns_topic.alerts.arn
      PRICE_CHANGE_THRESHOLD = var.price_change_threshold
      PRICE_HISTORY_TABLE    = aws_dynamodb_table.price_history.name
      MOVING_AVERAGE_WINDOW  = var.moving_average_window
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.stream_processor,
    aws_iam_role_policy.lambda_policy
  ]

  tags = {
    Project = local.name
  }
}

resource "aws_lambda_event_source_mapping" "kinesis_to_lambda" {
  event_source_arn  = aws_kinesis_stream.stock_data.arn
  function_name     = aws_lambda_function.stream_processor.arn
  starting_position = "LATEST"

  batch_size                        = var.lambda_batch_size
  maximum_batching_window_in_seconds = 10
  bisect_batch_on_function_error    = true
  maximum_retry_attempts            = 3
}
