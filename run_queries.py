#!/usr/bin/env python3
"""Run the helpdesk reporting queries in queries/ against a demo database.

Standard library only. By default this builds a fresh in-memory SQLite
database from schema.sql + seed.sql, runs every named query, and prints
formatted tables:

    python3 run_queries.py                     # all reports
    python3 run_queries.py --list              # list report names
    python3 run_queries.py --query sla_breaches
    python3 run_queries.py --query sla_breaches,aging_buckets --json
    python3 run_queries.py --db demo.db        # keep the demo DB in a file
    python3 run_queries.py --as-of "2026-12-20 09:00:00"

Time-based reports take an :as_of parameter instead of calling
datetime('now') inside the SQL, so the demo output is reproducible and
the same queries can be re-run "as of" any moment for a real export.
"""

from __future__ import annotations

import argparse
import json
import re
import sqlite3
import sys
from dataclasses import dataclass
from datetime import datetime
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_AS_OF = "2026-12-19 12:00:00"  # matches the seed data's "now"

_HEADER_RE = re.compile(r"^--\s*(name|description):\s*(.+)$", re.MULTILINE)


@dataclass(frozen=True)
class Query:
    name: str
    description: str
    sql: str
    path: Path


@dataclass
class Result:
    query: Query
    columns: list[str]
    rows: list[tuple]


def load_queries(queries_dir: Path = BASE_DIR / "queries") -> list[Query]:
    """Load every .sql file in queries_dir, in filename order.

    Each file declares its report name and description in header comments:
        -- name: sla_breaches
        -- description: Open tickets past their deadline.
    Files without a name header fall back to their filename stem.
    """
    queries: list[Query] = []
    seen: set[str] = set()
    for path in sorted(queries_dir.glob("*.sql")):
        sql = path.read_text(encoding="utf-8")
        headers = dict(_HEADER_RE.findall(sql))
        name = headers.get("name", path.stem).strip()
        if name in seen:
            raise ValueError(f"duplicate query name {name!r} in {path}")
        seen.add(name)
        queries.append(
            Query(name=name,
                  description=headers.get("description", "").strip(),
                  sql=sql,
                  path=path)
        )
    if not queries:
        raise ValueError(f"no .sql queries found in {queries_dir}")
    return queries


def build_db(db_path: str = ":memory:",
             schema_path: Path = BASE_DIR / "schema.sql",
             seed_path: Path = BASE_DIR / "seed.sql") -> sqlite3.Connection:
    """Create a database from schema.sql + seed.sql.

    With a file path, an existing demo database is rebuilt from scratch
    (tables dropped first) so reruns never fail on duplicate keys.
    """
    conn = sqlite3.connect(db_path)
    conn.execute("PRAGMA foreign_keys = ON")
    if db_path != ":memory:":
        conn.executescript(
            "DROP VIEW IF EXISTS v_open_tickets;"
            "DROP TABLE IF EXISTS tickets;"
            "DROP TABLE IF EXISTS sla_policies;"
            "DROP TABLE IF EXISTS categories;"
            "DROP TABLE IF EXISTS users;"
        )
    conn.executescript(schema_path.read_text(encoding="utf-8"))
    conn.executescript(seed_path.read_text(encoding="utf-8"))
    conn.commit()
    return conn


def run_query(conn: sqlite3.Connection, query: Query, as_of: str) -> Result:
    # Only bind :as_of when the SQL actually uses it; sqlite3 rejects
    # unused named parameters in some versions.
    params = {"as_of": as_of} if ":as_of" in query.sql else {}
    cursor = conn.execute(query.sql, params)
    columns = [d[0] for d in cursor.description]
    return Result(query=query, columns=columns, rows=cursor.fetchall())


def run_queries(conn: sqlite3.Connection, queries: list[Query],
                as_of: str) -> list[Result]:
    return [run_query(conn, q, as_of) for q in queries]


def _format_value(value) -> str:
    if value is None:
        return "-"
    if isinstance(value, float):
        return f"{value:g}"
    return str(value)


def format_table(result: Result) -> str:
    """Render one result as a plain-text table with a title line."""
    cells = [[_format_value(v) for v in row] for row in result.rows]
    widths = [len(c) for c in result.columns]
    for row in cells:
        widths = [max(w, len(cell)) for w, cell in zip(widths, row)]

    def render(row: list[str]) -> str:
        return " | ".join(cell.ljust(w) for cell, w in zip(row, widths)).rstrip()

    lines = [
        f"== {result.query.name} ==",
        result.query.description,
        render(result.columns),
        "-+-".join("-" * w for w in widths),
    ]
    lines.extend(render(row) for row in cells)
    if not cells:
        lines.append("(no rows)")
    lines.append(f"({len(cells)} row{'s' if len(cells) != 1 else ''})")
    return "\n".join(lines)


def results_to_json(results: list[Result], as_of: str) -> str:
    payload = {
        "as_of": as_of,
        "results": {
            r.query.name: {
                "description": r.query.description,
                "columns": r.columns,
                "rows": [dict(zip(r.columns, row)) for row in r.rows],
            }
            for r in results
        },
    }
    return json.dumps(payload, indent=2)


def _parse_as_of(value: str) -> str:
    for fmt in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"):
        try:
            return datetime.strptime(value, fmt).strftime("%Y-%m-%d %H:%M:%S")
        except ValueError:
            continue
    raise argparse.ArgumentTypeError(
        f"invalid --as-of {value!r}; use 'YYYY-MM-DD HH:MM:SS'")


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Run SQL helpdesk reporting queries on the demo database.")
    parser.add_argument("--list", action="store_true",
                        help="list available report names and exit")
    parser.add_argument("--query", metavar="NAME[,NAME...]", action="append",
                        help="run only these reports (comma-separated, "
                             "repeatable)")
    parser.add_argument("--json", action="store_true",
                        help="output JSON instead of text tables")
    parser.add_argument("--db", metavar="PATH", default=":memory:",
                        help="build the demo database in this file "
                             "(default: in memory, rebuilt each run)")
    parser.add_argument("--as-of", type=_parse_as_of, default=DEFAULT_AS_OF,
                        metavar="'YYYY-MM-DD HH:MM:SS'",
                        help=f"reporting timestamp (default: {DEFAULT_AS_OF}, "
                             "the seed data's 'now')")
    args = parser.parse_args(argv)

    try:
        queries = load_queries()
    except (OSError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 2

    if args.list:
        for q in queries:
            print(f"{q.name:<24} {q.description}")
        return 0

    if args.query:
        wanted = [n.strip() for group in args.query
                  for n in group.split(",") if n.strip()]
        by_name = {q.name: q for q in queries}
        unknown = [n for n in wanted if n not in by_name]
        if unknown:
            print(f"error: unknown query: {', '.join(unknown)}",
                  file=sys.stderr)
            print("available: " + ", ".join(by_name), file=sys.stderr)
            return 2
        queries = [by_name[n] for n in wanted]

    conn = build_db(args.db)
    try:
        results = run_queries(conn, queries, args.as_of)
    finally:
        conn.close()

    if args.json:
        print(results_to_json(results, args.as_of))
    else:
        print(f"Helpdesk reports as of {args.as_of} "
              f"(demo data: 29 fictional tickets, 30 Nov - 19 Dec 2026)\n")
        print("\n\n".join(format_table(r) for r in results))
    return 0


if __name__ == "__main__":
    sys.exit(main())
