#!/usr/bin/env python3
"""
simulate_receipt.py
===================
Simule l'arrivée d'un ticket de caisse Cymbal Superstore
en publiant un message sur le topic Pub/Sub.

Usage:
    # Message nominal
    python simulate_receipt.py --project MY_PROJECT --topic retail-receipts

    # Publier 5 tickets aléatoires d'un coup
    python simulate_receipt.py --project MY_PROJECT --topic retail-receipts --count 5

    # Message invalide (champs manquants) pour tester la gestion d'erreur
    python simulate_receipt.py --project MY_PROJECT --topic retail-receipts --bad

Prérequis:
    pip install google-cloud-pubsub
    gcloud auth application-default login
"""

import argparse
import json
import random
import sys
from datetime import datetime, timezone, timedelta

from google.cloud import pubsub_v1

# ---------------------------------------------------------------------------
# Catalogue Cymbal Superstore
# ---------------------------------------------------------------------------
STORES = [
    {"store_id": "CYM-NYC-001",  "store_name": "Cymbal Superstore NYC 5th Ave"},
    {"store_id": "CYM-NYC-002",  "store_name": "Cymbal Superstore NYC Brooklyn"},
    {"store_id": "CYM-LA-001",   "store_name": "Cymbal Superstore Los Angeles"},
    {"store_id": "CYM-CHI-001",  "store_name": "Cymbal Superstore Chicago"},
    {"store_id": "CYM-MTL-001",  "store_name": "Cymbal Superstore Montréal"},
]

PRODUCTS = [
    {"sku": "SKU-CYM-00421", "name": "Cymbal Wireless Headphones Pro",   "unit_price": 129.99},
    {"sku": "SKU-CYM-00835", "name": "Cymbal Smart Watch Series 3",       "unit_price": 199.99},
    {"sku": "SKU-CYM-01102", "name": "Cymbal USB-C Hub 7-in-1",           "unit_price":  39.99},
    {"sku": "SKU-CYM-01250", "name": "Cymbal Bluetooth Speaker Mini",     "unit_price":  59.99},
    {"sku": "SKU-CYM-01837", "name": "Cymbal Laptop Stand Aluminium",     "unit_price":  49.99},
    {"sku": "SKU-CYM-02014", "name": "Cymbal Mechanical Keyboard TKL",    "unit_price":  89.99},
    {"sku": "SKU-CYM-02201", "name": "Cymbal Webcam 4K Ultra",            "unit_price":  79.99},
    {"sku": "SKU-CYM-02388", "name": "Cymbal Smart Home Hub v2",          "unit_price": 149.99},
    {"sku": "SKU-CYM-02500", "name": "Cymbal Portable Charger 20000mAh",  "unit_price":  44.99},
    {"sku": "SKU-CYM-02677", "name": "Cymbal Gaming Mouse RGB",           "unit_price":  69.99},
]

PAYMENT_METHODS = ["CARD", "CARD", "CARD", "CASH", "VOUCHER", "MIXED"]
TAX_RATE = 0.10  # 10 %


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def make_transaction_id() -> str:
    now = datetime.now(timezone.utc)
    suffix = random.randint(100000, 999999)
    return f"TXN-{now.strftime('%Y%m%d')}-{suffix}"


def make_receipt(offset_minutes: int = 0) -> dict:
    """Generate a realistic random Cymbal Superstore receipt."""
    store    = random.choice(STORES)
    products = random.sample(PRODUCTS, k=random.randint(1, 4))
    items    = []

    for product in products:
        quantity = random.randint(1, 3)
        discount = round(product["unit_price"] * random.choice([0, 0, 0, 0.10, 0.15]), 2)
        items.append({
            "sku":        product["sku"],
            "name":       product["name"],
            "quantity":   quantity,
            "unit_price": product["unit_price"],
            "discount":   discount,
        })

    subtotal = round(
        sum(i["unit_price"] * i["quantity"] - i["discount"] * i["quantity"] for i in items), 2
    )
    tax      = round(subtotal * TAX_RATE, 2)
    total    = round(subtotal + tax, 2)

    ts = datetime.now(timezone.utc) - timedelta(minutes=offset_minutes)

    return {
        "store_id":        store["store_id"],
        "store_name":      store["store_name"],
        "transaction_id":  make_transaction_id(),
        "timestamp":       ts.isoformat(),
        "cashier_id":      f"EMP-{random.randint(10, 99):03d}",
        "customer_id":     f"CUST-{random.randint(10000, 99999)}" if random.random() > 0.2 else None,
        "items":           items,
        "subtotal":        subtotal,
        "tax":             tax,
        "total":           total,
        "payment_method":  random.choice(PAYMENT_METHODS),
    }


def make_bad_message() -> dict:
    """Message intentionnellement invalide (champs requis manquants)."""
    return {
        "store_id":  "CYM-NYC-001",
        # transaction_id, timestamp, items, total sont absents → validation KO
        "cashier_id": "EMP-999",
    }


def publish(project_id: str, topic_name: str, payload: dict) -> str:
    publisher  = pubsub_v1.PublisherClient()
    topic_path = publisher.topic_path(project_id, topic_name)
    data       = json.dumps(payload, ensure_ascii=False, default=str).encode("utf-8")
    future     = publisher.publish(topic_path, data)
    return future.result()  # message_id


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
def main() -> None:
    parser = argparse.ArgumentParser(
        description="Cymbal Superstore — simulateur de tickets de caisse Pub/Sub"
    )
    parser.add_argument("--project", required=True, help="GCP Project ID")
    parser.add_argument("--topic",   required=True, help="Pub/Sub topic name")
    parser.add_argument("--count",   type=int, default=1, help="Nombre de messages à publier")
    parser.add_argument("--bad",     action="store_true",  help="Publier un message invalide")
    args = parser.parse_args()

    if args.bad:
        payload    = make_bad_message()
        message_id = publish(args.project, args.topic, payload)
        print(f"[BAD MESSAGE] publié → message_id={message_id}")
        print(json.dumps(payload, indent=2))
        return

    for i in range(args.count):
        payload    = make_receipt(offset_minutes=i)
        message_id = publish(args.project, args.topic, payload)
        print(
            f"[{i+1}/{args.count}] ✓ {payload['transaction_id']} | "
            f"{payload['store_id']} | "
            f"${payload['total']:.2f} {payload['payment_method']} | "
            f"msg_id={message_id}"
        )

    print(f"\n{args.count} message(s) publiés sur projects/{args.project}/topics/{args.topic}")
    print("→ Vérifier dans BQ :")
    print(f"   bq query --use_legacy_sql=false \\")
    print(f"     'SELECT transaction_id, store_id, total_amount, payment_method, ingestion_timestamp")
    print(f"      FROM `{args.project}.retail_demo.transactions`")
    print(f"      ORDER BY ingestion_timestamp DESC LIMIT 10'")


if __name__ == "__main__":
    main()
