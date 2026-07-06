resource "aws_dynamodb_table" "price_history" {
  name         = "${local.name}-price-history"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "symbol"

  attribute {
    name = "symbol"
    type = "S"
  }

  tags = {
    Project = local.name
  }
}
