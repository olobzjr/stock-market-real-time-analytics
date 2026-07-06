# Stock Market Real-Time Data Analytics Pipeline (Terraform)

Kinesis (streaming) -> Lambda (processing) -> S3 / Glue / Athena (historical queries) -> SNS (trend alerts)

## File layout

```
.
├── main.tf                     # provider, terraform block, data sources, locals
├── variables.tf                # input variables
├── kinesis.tf                  # Kinesis Data Stream
├── s3.tf                       # raw-data bucket + Athena results bucket
├── sns.tf                      # SNS topic + optional email subscription
├── iam.tf                      # Lambda execution role/policy
├── dynamodb.tf                  # per-symbol price history / moving-average table
├── lambda.tf                   # Lambda function, log group, event source mapping
├── glue_athena.tf               # Glue database/table + Athena workgroup
├── outputs.tf                  # stack outputs
├── lambda/
│   └── index.py                # Lambda source (zipped automatically by Terraform)
└── terraform.tfvars.example    # copy to terraform.tfvars and edit
```

## Prerequisites

- Terraform >= 1.5
- AWS credentials configured (env vars, `~/.aws/credentials`, or an assumed role)
- No manual zipping needed — the `archive` provider builds `stream_processor.zip` from `lambda/index.py` automatically on `plan`/`apply`.

## Deploy

```bash
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars: set alert_email, aws_region, etc.

terraform init
terraform plan -var-file=terraform.tfvars
terraform apply -var-file=terraform.tfvars
```

If you leave `alert_email` blank, the SNS subscription resource is skipped entirely (`count = 0`) — no manual "pending confirmation" email to deal with until you're ready.

## Trend detection: how it actually works now

Trend detection no longer trusts a `change_percent` field from the producer — Lambda computes it itself:

1. For each incoming tick, Lambda reads that symbol's rolling price window (last `moving_average_window` ticks, default 20) from the `price_history` DynamoDB table.
2. It computes the **moving average from ticks seen before this one**, then compares the new price against it: `pct_change = (price - moving_avg) / moving_avg * 100`.
3. It appends the new price to the window (trimmed to the last N), writes it back to DynamoDB, and enriches the record with `moving_avg` and `change_percent` before it's written to S3 — so Athena queries reflect the actual moving average at that point in time, not something the producer made up.
4. If `abs(pct_change) >= price_change_threshold`, it publishes to SNS.
5. The **first tick** for a symbol has no history yet, so no comparison/alert happens on it — it just seeds the window.

**Important:** for this to be correct, your producer should use the **stock symbol as the Kinesis partition key** (e.g. `put-record --partition-key AAPL`). Kinesis guarantees a given partition key always lands on the same shard, and a shard is only ever processed by one Lambda invocation at a time — so there's no race condition on the same symbol's DynamoDB item between concurrent invocations. If you instead partition randomly, two shards could process the same symbol at once and step on each other's read-then-write.

## Testing the pipeline

Push a few ticks for the same symbol so a moving average can build up:

```bash
for price in 190.00 190.50 191.20 192.00 205.00; do
  aws kinesis put-record \
    --stream-name stock-analytics-stream \
    --partition-key AAPL \
    --data "{\"symbol\":\"AAPL\",\"price\":$price,\"volume\":102345,\"timestamp\":\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"}"
  sleep 2
done
```

The last tick (a jump to 205.00) should compute a `change_percent` well above the default 5% threshold against the moving average of the prior four prices, and trigger an SNS alert. Every record — enriched with the computed `moving_avg` and `change_percent` — is written to S3 under `data/year=/month=/day=/hour=/` for Athena.

## Querying historical data in Athena

1. Athena console -> switch to workgroup `stock-analytics-workgroup`.
2. Run:
   ```sql
   SELECT * FROM stock_analytics_db.stock_data
   WHERE year = '2026' AND month = '07' AND day = '05'
   ORDER BY "timestamp" DESC
   LIMIT 100;
   ```
   Partition projection is enabled, so there's no need to run `MSCK REPAIR TABLE` or a Glue Crawler — new partitions become queryable as soon as data lands in S3.

## Tearing down

```bash
terraform destroy -var-file=terraform.tfvars
```

Terraform manages dependency ordering itself, so you shouldn't hit the CloudFormation-style `ROLLBACK_FAILED` issue from before — but two things are still worth knowing:

- The S3 buckets are **not** force-destroyed. If they contain objects, `terraform destroy` will fail on them — empty the buckets first (`aws s3 rm s3://<bucket> --recursive`) or add `force_destroy = true` to the `aws_s3_bucket` resources if you want destroy to always succeed.
- The CloudWatch Log Group has an explicit name (`/aws/lambda/${project_name}-stream-processor`), same as the CloudFormation version. If you destroy and recreate the stack quickly, Lambda may have already recreated the log group by invoking once — Terraform will show a "already exists" error on `apply` in that edge case; delete the log group manually if that happens.

## Cost / tuning notes

- The `price_history` DynamoDB table uses `PAY_PER_REQUEST` billing — no capacity planning needed, and cost stays proportional to actual tick volume (one read + one write per tick per symbol).
- `moving_average_window` controls how many recent ticks are averaged (default 20). A smaller window reacts faster to real moves but is noisier; a larger window is smoother but slower to flag genuine trend changes.
- DynamoDB item size is capped at 400KB, so an enormous window (thousands of prices) per symbol isn't realistic — for very long lookback periods, consider aggregating into e.g. hourly averages instead of storing every raw tick.
