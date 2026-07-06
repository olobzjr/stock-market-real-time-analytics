import json
import base64
import os
import uuid
import datetime
import boto3
from decimal import Decimal

s3 = boto3.client('s3')
sns = boto3.client('sns')
dynamodb = boto3.resource('dynamodb')

RAW_BUCKET = os.environ['RAW_BUCKET']
TOPIC_ARN = os.environ['SNS_TOPIC_ARN']
THRESHOLD = float(os.environ.get('PRICE_CHANGE_THRESHOLD', '5'))
TABLE_NAME = os.environ['PRICE_HISTORY_TABLE']
WINDOW_SIZE = int(os.environ.get('MOVING_AVERAGE_WINDOW', '20'))

table = dynamodb.Table(TABLE_NAME)


def _to_decimal(value):
    # DynamoDB's Python SDK requires Decimal, not float, for number attributes.
    return Decimal(str(value))


def update_trend(symbol, price):
    """
    Reads the symbol's rolling price window from DynamoDB, computes the moving
    average from ticks seen BEFORE this one, then appends the new price and
    writes the window back.

    Returns (moving_avg_before, pct_change_vs_moving_avg). Both are None if
    this is the first tick ever seen for the symbol (nothing to compare yet).
    """
    resp = table.get_item(Key={'symbol': symbol})
    item = resp.get('Item')
    price_dec = _to_decimal(price)
    now_iso = datetime.datetime.utcnow().isoformat()

    if not item or not item.get('price_window'):
        table.put_item(Item={
            'symbol': symbol,
            'price_window': [price_dec],
            'last_price': price_dec,
            'updated_at': now_iso,
        })
        return None, None

    window = [Decimal(str(p)) for p in item['price_window']]
    moving_avg = sum(window) / len(window)
    pct_change = float((price_dec - moving_avg) / moving_avg * 100) if moving_avg != 0 else 0.0

    window.append(price_dec)
    if len(window) > WINDOW_SIZE:
        window = window[-WINDOW_SIZE:]

    table.put_item(Item={
        'symbol': symbol,
        'price_window': window,
        'last_price': price_dec,
        'updated_at': now_iso,
    })

    return float(moving_avg), pct_change


def handler(event, context):
    now = datetime.datetime.utcnow()
    prefix = "data/year={:04d}/month={:02d}/day={:02d}/hour={:02d}".format(
        now.year, now.month, now.day, now.hour
    )
    records_out = []

    for rec in event.get('Records', []):
        payload = base64.b64decode(rec['kinesis']['data'])
        try:
            data = json.loads(payload)
        except Exception as e:
            print(f"Skipping unparseable record: {e}")
            continue

        symbol = data.get('symbol', 'UNKNOWN')
        price = data.get('price')

        moving_avg = None
        pct_change = None

        if price is not None and symbol != 'UNKNOWN':
            try:
                moving_avg, pct_change = update_trend(symbol, float(price))
            except Exception as e:
                print(f"Trend update failed for {symbol}: {e}")

        # Enrich the record we persist to S3 with what was actually computed,
        # so historical Athena queries reflect the real moving average at the time.
        if moving_avg is not None:
            data['moving_avg'] = round(moving_avg, 4)
        if pct_change is not None:
            data['change_percent'] = round(pct_change, 4)

        records_out.append(json.dumps(data))

        if pct_change is not None and abs(pct_change) >= THRESHOLD:
            message = (
                f"Stock Alert: {symbol} is {pct_change:.2f}% away from its "
                f"{WINDOW_SIZE}-tick moving average "
                f"(price={price}, moving_avg={round(moving_avg, 4)}) at {now.isoformat()}Z"
            )
            sns.publish(
                TopicArn=TOPIC_ARN,
                Subject=f"Stock Alert: {symbol}",
                Message=message
            )

    if records_out:
        key = f"{prefix}/{uuid.uuid4()}.json"
        body = "\n".join(records_out)
        s3.put_object(Bucket=RAW_BUCKET, Key=key, Body=body.encode('utf-8'))

    return {"statusCode": 200, "processed": len(records_out)}
