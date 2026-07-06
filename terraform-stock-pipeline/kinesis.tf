resource "aws_kinesis_stream" "stock_data" {
  name             = "${local.name}-stream"
  shard_count      = var.kinesis_shard_count
  retention_period = var.kinesis_retention_hours

  encryption_type = "KMS"
  kms_key_id      = "alias/aws/kinesis"

  tags = {
    Project = local.name
  }
}
