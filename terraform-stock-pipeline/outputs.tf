output "kinesis_stream_name" {
  description = "Name of the Kinesis Data Stream to send stock ticks to."
  value       = aws_kinesis_stream.stock_data.name
}

output "kinesis_stream_arn" {
  description = "ARN of the Kinesis Data Stream."
  value       = aws_kinesis_stream.stock_data.arn
}

output "raw_data_bucket_name" {
  description = "S3 bucket storing processed historical stock data (queried by Athena)."
  value       = aws_s3_bucket.raw_data.bucket
}

output "athena_results_bucket_name" {
  description = "S3 bucket where Athena query results are stored."
  value       = aws_s3_bucket.athena_results.bucket
}

output "glue_database_name" {
  description = "Glue database used by Athena."
  value       = aws_glue_catalog_database.stock_db.name
}

output "glue_table_name" {
  description = "Glue table for querying stock data in Athena."
  value       = aws_glue_catalog_table.stock_data.name
}

output "athena_workgroup_name" {
  description = "Athena workgroup to run queries in."
  value       = aws_athena_workgroup.stock_wg.name
}

output "sns_topic_arn" {
  description = "SNS topic ARN for stock trend alerts."
  value       = aws_sns_topic.alerts.arn
}

output "price_history_table_name" {
  description = "DynamoDB table storing each symbol's rolling price window / moving average state."
  value       = aws_dynamodb_table.price_history.name
}

output "lambda_function_name" {
  description = "Name of the stream-processing Lambda function."
  value       = aws_lambda_function.stream_processor.function_name
}
