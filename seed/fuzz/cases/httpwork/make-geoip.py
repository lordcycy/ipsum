#!/usr/bin/env python3
"""Build geoip.txt from a DB-IP Lite IP-to-Country CSV.

Operator tool, not part of the served site. The registry's country
lookup (country-lookup.t) reads geoip.txt, one "/24 prefix country"
line, and the file can never hold a full table: the seed reads a
file into a 1 MB buffer and the working list holds at most 8192
items, while a full IPv4 /24 table is 14,490,429 lines (~203 MB).
So this builds a PARTIAL file for the countries the operator names,
taking the largest ranges first, capped at 8000 lines. It pre-fills
the country only for visitors whose /24 happens to be in it; everyone
else gets an empty country field and types it. See DATA.md.

Usage:
    curl -sSfL -o dbip-country-lite-YYYY-MM.csv.gz \
        https://download.db-ip.com/free/dbip-country-lite-YYYY-MM.csv.gz
    gunzip dbip-country-lite-YYYY-MM.csv.gz
    python3 make-geoip.py dbip-country-lite-YYYY-MM.csv.gz CA US > geoip.txt

The CSV is free, no account, updated monthly, CC BY 4.0: pages that
use its results must link back to DB-IP.com.
"""

import gzip
import ipaddress
import sys

MAX_LINES = 8000

# Two-letter code to the full name the form shows. Codes missing here
# are written as the code itself (e.g. "8.8.8 US"); the visitor can
# still change the field. Extend this table when adding a country.
NAMES = {
    "AU": "Australia", "BR": "Brazil", "CA": "Canada", "CN": "China",
    "DE": "Germany", "FR": "France", "GB": "United Kingdom",
    "IN": "India", "IT": "Italy", "JP": "Japan", "KR": "South Korea",
    "MX": "Mexico", "NL": "Netherlands", "US": "United States",
}


def open_csv(path):
    if path.endswith(".gz"):
        return gzip.open(path, "rt")
    return open(path, "r")


def main(argv):
    if len(argv) < 3:
        print("usage: make-geoip.py dbip-country-lite-YYYY-MM.csv[.gz] "
              "CC [CC ...]", file=sys.stderr)
        return 2
    wanted = set(code.upper() for code in argv[2:])
    ranges = []
    with open_csv(argv[1]) as handle:
        for line in handle:
            parts = line.strip().split(",")
            if len(parts) != 3:
                continue
            first, last, code = parts
            if code not in wanted:
                continue
            try:
                start = int(ipaddress.IPv4Address(first))
                end = int(ipaddress.IPv4Address(last))
            except ValueError:
                continue  # IPv6 ranges: the listener is IPv4-only.
            ranges.append((end - start, start, end, code))
    # Largest ranges first: the most address space per line.
    ranges.sort(reverse=True)
    lines = 0
    for _size, start, end, code in ranges:
        first24 = start >> 8
        last24 = end >> 8
        name = NAMES.get(code, code)
        for prefix in range(first24, last24 + 1):
            if lines >= MAX_LINES:
                return 0
            # The lookup keys on the first three parts only, so the
            # line holds three octets, not the full base address.
            dotted = str(ipaddress.IPv4Address(prefix << 8))
            print(f"{dotted.rsplit('.', 1)[0]} {name}")
            lines += 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
