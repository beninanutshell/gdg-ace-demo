"""
Cloud Run Function (2nd gen) — Cymbal Superstore Receipt Processor
==================================================================
Trigger  : Pub/Sub topic via EventArc (CloudEvent)
Action   : Transform receipt payload → insert row into BigQuery

Payload example (receipt Cymbal Superstore):
{
  "store_id": "CYM-NYC-001",
  "store_name": "Cymbal Superstore NYC 5th Ave",
  "transaction_id": "TXN-20240315-084521",
  "timestamp": "2024-03-15T14:45:21Z",
  "cashier_id": "EMP-042",
  "customer_id": "CUST-B2C-98765",
  "items": [
    {"sku": "SKU-CYM-00421", "name": "Cymbal Wireless Headphones Pro", "quantity": 1, "unit_price": 129.99, "discount": 0.0},
    {"sku": "SKU-CYM-00835", "name": "Cymbal Smart Watch Series 3",    "quantity": 1, "unit_price": 199.99, "discount": 20.00},
    {"sku": "SKU-CYM-01102", "name": "Cymbal USB-C Hub 7-in-1",        "quantity": 2, "unit_price": 39.99,  "discount": 0.0}
  ],
  "subtotal": 409.96,
  "tax": 36.90,
  "total": 426.86,
  "payment_method": "CARD"
}
"""

import base64
import json
import logging
import os
from datetime import datetime, timezone
from typing import Any

import functions_framework
from google.cloud import bigquery
from google.cloud.exceptions import GoogleCloudError

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------
logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(name)s — %(message)s",
)
logger = logging.getLogger("receipt-processor")

# ---------------------------------------------------------------------------
# Configuration (injected via environment variables from Terraform)
# ---------------------------------------------------------------------------
PROJECT_ID = os.environ["PROJECT_ID"]
DATASET_ID = os.environ.get("DATASET_ID", "retail_demo")
TABLE_ID   = os.environ.get("TABLE_ID", "transactions")
TABLE_REF  = f"{PROJECT_ID}.{DATASET_ID}.{TABLE_ID}"

# Re-use the BQ client across warm invocations (global scope = one per instance)
_bq_client: bigquery.Client | None = None


def get_bq_client() -> bigquery.Client:
    """Lazy singleton — avoids re-creating the client on every invocation."""
    global _bq_client
    if _bq_client is None:
        _bq_client = bigquery.Client(project=PROJECT_ID)
    return _bq_client


# ---------------------------------------------------------------------------
# Transformation logic
# ---------------------------------------------------------------------------
def transform_receipt(payload: dict[str, Any]) -> dict[str, Any]:
    """
    Transform raw receipt payload into a BigQuery-ready row.

    Transformations applied:
    - Flatten nested items list to JSON string
    - Compute total_discount (sum across all line items)
    - Compute item_count (sum of quantities)
    - Compute effective_total as a cross-check field
    - Add ingestion_timestamp (processing time, UTC)
    - Normalise payment_method to uppercase
    """
    items: list[dict] = payload.get("items", [])

    # Aggregate line-item metrics
    total_discount = round(
        sum(item.get("discount", 0.0) * item.get("quantity", 1) for item in items), 2
    )
    item_count = sum(item.get("quantity", 1) for item in items)

    # Cross-check: subtotal - total_discount + tax should equal total
    subtotal = round(float(payload.get("subtotal", 0.0)), 2)
    tax      = round(float(payload.get("tax", 0.0)), 2)
    total    = round(float(payload.get("total", 0.0)), 2)
    effective_total = round(subtotal - total_discount + tax, 2)

    if abs(effective_total - total) > 0.01:
        logger.warning(
            "Total mismatch on %s: declared=%.2f computed=%.2f",
            payload.get("transaction_id"),
            total,
            effective_total,
        )

    return {
        # --- Identifiers ---
        "transaction_id":        payload["transaction_id"],
        "store_id":              payload["store_id"],
        "store_name":            payload.get("store_name", ""),
        "cashier_id":            payload.get("cashier_id"),
        "customer_id":           payload.get("customer_id"),
        # --- Timestamps ---
        "transaction_timestamp": payload["timestamp"],          # original event time
        "ingestion_timestamp":   datetime.now(timezone.utc).isoformat(),  # processing time
        # --- Line items (stored as JSON string for flexibility) ---
        "items":                 json.dumps(items, ensure_ascii=False),
        "item_count":            item_count,
        # --- Financials ---
        "subtotal":              subtotal,
        "tax_amount":            tax,
        "total_discount":        total_discount,
        "total_amount":          total,
        "effective_total":       effective_total,
        # --- Payment ---
        "payment_method":        payload.get("payment_method", "UNKNOWN").upper(),
    }


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------
@functions_framework.cloud_event
def process_receipt(cloud_event) -> None:
    """
    CloudEvent entry point — triggered by a Pub/Sub message via EventArc.

    The Pub/Sub message data is base64-encoded in:
        cloud_event.data["message"]["data"]
    """
    # --- 1. Decode Pub/Sub envelope ---
    try:
        encoded = cloud_event.data["message"]["data"]
        raw_payload: dict = json.loads(base64.b64decode(encoded).decode("utf-8"))
    except (KeyError, TypeError, json.JSONDecodeError, UnicodeDecodeError) as exc:
        logger.error("Failed to decode Pub/Sub message: %s", exc)
        # Returning without raising → ACK the message (avoid infinite retry on bad data)
        return

    transaction_id = raw_payload.get("transaction_id", "<unknown>")
    logger.info("Processing transaction: %s", transaction_id)

    # --- 2. Validate required fields ---
    required_fields = {"transaction_id", "store_id", "timestamp", "items", "total"}
    missing = required_fields - raw_payload.keys()
    if missing:
        logger.error("Missing required fields %s — discarding message", missing)
        return  # ACK bad message, do not retry

    # --- 3. Transform ---
    try:
        row = transform_receipt(raw_payload)
    except Exception as exc:
        logger.error("Transformation error for %s: %s", transaction_id, exc)
        return

    # --- 4. Insert into BigQuery ---
    try:
        errors = get_bq_client().insert_rows_json(TABLE_REF, [row])
        if errors:
            # insert_rows_json returns a list of row errors — raise to trigger retry
            logger.error("BigQuery insertion errors for %s: %s", transaction_id, errors)
            raise RuntimeError(f"BigQuery streaming insert failed: {errors}")
    except GoogleCloudError as exc:
        logger.error("GoogleCloudError inserting %s: %s", transaction_id, exc)
        raise  # Re-raise → NACK → EventArc will retry

    logger.info(
        "✓ Transaction %s inserted into %s (store=%s, total=%.2f %s)",
        transaction_id,
        TABLE_REF,
        row["store_id"],
        row["total_amount"],
        row["payment_method"],
    )