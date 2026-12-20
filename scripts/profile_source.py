"""Profile the original training INSERT statements without SQL Server or printing contacts."""
from pathlib import Path
from decimal import Decimal
from collections import Counter, defaultdict
import re
import json
import argparse
import datetime as dt

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / "data" / "training"
TABLES = ("branch", "product", "retailer_contact", "order_header", "order_details")
ROW_START = re.compile(r"^\s*\(\d+\s*,")
TOKEN = re.compile(r"(?:N?'(?:''|[^'])*'|NULL|[^,]+)(?:,|$)")

def rows(table):
    """The provided exporter writes one VALUES tuple per line, with escaped SQL strings."""
    with (DATA / f"{table}.sql").open(encoding="utf-8-sig") as stream:
        for line in stream:
            if not ROW_START.match(line):
                continue
            body = line.strip().rstrip(",;").removesuffix(")")[1:]
            yield [m.group().rstrip(",").strip() for m in TOKEN.finditer(body)]

def integer(value):
    return None if value == "NULL" else int(value)

def date(value):
    return None if value == "NULL" else dt.datetime.strptime(value[1:9], "%Y%m%d").date()

def profile():
    sizes = {"branch": 13, "product": 11, "retailer_contact": 34, "order_header": 10, "order_details": 9}
    keys, counts, hdr = {}, {}, {}
    for table in TABLES[:-1]:
        keys[table] = set()
        counts[table] = 0
        for row in rows(table):
            assert len(row) == sizes[table], f"Unexpected column count for {table}"
            key = int(row[0])
            assert key not in keys[table], f"Duplicate natural key in {table}"
            keys[table].add(key)
            counts[table] += 1
            if table == "order_header":
                hdr[key] = (integer(row[4]), integer(row[6]), date(row[7]))
    days = [r[2] for r in hdr.values() if r[2] is not None]
    aggregates = defaultdict(lambda: [0, Decimal(0), Decimal(0)])
    orphans = Counter({k: 0 for k in ("order_header", "product", "branch", "retailer_contact", "date")})
    detail_keys = set()
    revenue, cost = Decimal(0), Decimal(0)
    missing_money = 0
    for row in rows("order_details"):
        assert len(row) == sizes["order_details"], "Unexpected details column count"
        key = int(row[0])
        assert key not in detail_keys, "Duplicate detail natural key"
        detail_keys.add(key)
        order, product = integer(row[1]), integer(row[3])
        header = hdr.get(order)
        orphans["order_header"] += header is None
        orphans["product"] += product not in keys["product"]
        contact, branch, day = header if header else (None, None, None)
        orphans["branch"] += branch not in keys["branch"]
        orphans["retailer_contact"] += contact not in keys["retailer_contact"]
        orphans["date"] += day is None
        if "NULL" in (row[5], row[6], row[8]):
            missing_money += 1
            continue
        ca = Decimal(row[5]) * Decimal(row[8])
        co = Decimal(row[5]) * Decimal(row[6])
        revenue, cost = revenue+ca, cost+co
        a = aggregates[str(day.year) if day else "unknown"]
        a[0] += 1
        a[1] += ca
        a[2] += co
    counts["order_details"] = len(detail_keys)
    money = lambda x: f"{x:.2f}"
    return {
        "scope": "Offline profiling of the supplied immutable SQL INSERT scripts; not a live SQL Server/SSIS execution.",
        "rows": counts, "unique_natural_keys": counts.copy(),
        "total_source_rows": sum(counts.values()),
        "order_date_min": str(min(days)), "order_date_max": str(max(days)),
        "calendar_days_inclusive": (max(days)-min(days)).days+1,
        "orphan_lookups_by_order_line": dict(orphans),
        "missing_monetary_inputs": missing_money,
        "revenue": money(revenue), "cost": money(cost), "margin": money(revenue-cost),
        "margin_pct": money(100*(revenue-cost)/revenue),
        "annual_metrics": {y: {"lines": a[0], "revenue": money(a[1]), "cost": money(a[2]), "margin": money(a[1]-a[2])} for y,a in sorted(aggregates.items())}
    }

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, help="Optional output JSON path.")
    args = parser.parse_args()
    result = json.dumps(profile(), indent=2, ensure_ascii=False)+"\n"
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(result, encoding="utf-8")
    print(result)
