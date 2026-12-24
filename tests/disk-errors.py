#!/usr/bin/env python3
"""Lists the errors rasdaemon recorded for one disk. Usage: disk-errors.py ras-mc_event.db 7:0

rasdaemon 0.8.0 reads the kernel's disk number (major * 2^20 + minor) with the C library's different layout, so it files disk
7:0 as "0:1792" and 259:0 as "0:66304". Nothing is lost, so this turns every number back before comparing. Ends with 1 if
there are none.
"""
import sqlite3
import sys


def real(filed):
    high, low = map(int, filed.split(":"))
    if low < 256:  # already a real number: a fixed rasdaemon would write these
        return filed
    return f"{low >> 8}:{high << 8 | low & 0xFF}"


rows = sqlite3.connect(sys.argv[1]).execute("select dev, error, count(*) from disk_errors group by dev, error").fetchall()
found = [f"{count} x {error}, filed as {dev}" for dev, error, count in rows if real(dev) == sys.argv[2]]
print("; ".join(found) or f"none for {sys.argv[2]} among {rows}")
sys.exit(not found)
