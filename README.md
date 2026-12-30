# SQL Support Queries

Helpdesk reporting in plain SQL: a small ticket schema, realistic demo data, and 12 named reporting queries, open queue, SLA breaches and at-risk tickets, resolution times, agent workload, reopen rate, aging, CSAT, weekly trend, and department summary, plus a dependency-free Python runner that executes them and prints the results.

## The problem

Every support team gets asked the same questions: *What's in the queue right now? What's about to breach SLA? Who's overloaded? Are we keeping up, or is the backlog growing?* In a real helpdesk those answers come from SQL against the ticketing database, and getting them right means being careful about definitions, what counts as "open", which tickets belong in a reopen-rate denominator, whether an agent with no tickets still shows up in a workload report. This project builds that reporting layer from scratch, with the definitions written down in each query.

## Features

- **Schema** (`schema.sql`), `users` (requesters and agents), `categories`, `sla_policies` (response/resolution targets per priority, as data rather than hard-coded numbers), and `tickets`, with foreign keys, `CHECK` constraints, reporting indexes, a trigger that fills in the SLA deadline from policy, and a `v_open_tickets` view.
- **Demo data** (`seed.sql`), 29 fictional tickets over three weeks (30 Nov - 19 Dec 2026), 4 agents, 8 requesters, 7 categories. Deliberately includes the awkward cases: breached and unassigned tickets, an on-hold ticket aging for a week, reopened tickets, missing CSAT surveys, and a P2 resolved in 30 hours against an 8-hour target.
- **12 named queries** (`queries/`), each is a standalone `.sql` file with its name and definition in a header comment:

  | Query | Question it answers |
  |---|---|
  | `open_by_priority` | Queue size, unassigned, and breached count per priority |
  | `open_by_category` | Where open work is piling up, and how old it is |
  | `sla_breaches` | Open tickets past deadline, worst first |
  | `sla_at_risk` | Tickets due within 8 hours, act on these now |
  | `avg_resolution_time` | Resolution hours by priority vs. the SLA target |
  | `agent_workload` | Open load, breaches, resolved volume, speed, CSAT per agent |
  | `reopen_rate` | Share of resolved tickets reopened, by category |
  | `aging_buckets` | How long open tickets have been waiting (0-1, 1-3, 3-7, 7+ days) |
  | `csat_summary` | Satisfaction by category, with survey response counts |
  | `weekly_trend` | Created vs. resolved per week, is the queue growing? |
  | `sla_attainment` | % meeting response and resolution SLA, by priority |
  | `department_summary` | Volume, open and breached counts, and CSAT by requester department |

- **Reproducible "as of" reporting**, time-based queries take an `:as_of` parameter instead of calling `datetime('now')`, so the demo output never changes and the same query can be re-run as of any moment.
- **Python runner** (`run_queries.py`), standard library only; builds the demo database in memory (or a file), runs all or selected queries, prints formatted tables or JSON.

## Tech

SQL (SQLite dialect) and Python 3.10+ standard library only (`sqlite3`, `argparse`, `json`). Zero external dependencies, no database server to install.

## Setup

```bash
git clone https://github.com/jaydoshi2510/sql-support-queries.git
cd sql-support-queries
python3 run_queries.py --list
```

## Usage

Run every report:

```bash
python3 run_queries.py
```

Run specific reports (comma-separated and/or repeat the flag):

```bash
python3 run_queries.py --query sla_breaches --query sla_at_risk
```

```
Helpdesk reports as of 2026-12-19 12:00:00 (demo data: 29 fictional tickets, 30 Nov - 19 Dec 2026)

== sla_breaches ==
Open tickets past their resolution deadline, worst first.
id | priority | subject                              | category       | assignee      | due_at              | hours_overdue
---+----------+--------------------------------------+----------------+---------------+---------------------+--------------
25 | P3       | Outlook search returns no results    | Email          | Priya Sharma  | 2026-12-13 09:00:00 | 147
24 | P3       | Laptop will not boot, black screen   | Hardware       | (unassigned)  | 2026-12-17 10:00:00 | 50
23 | P2       | Locked out after phone replacement   | Authentication | Liam Doyle    | 2026-12-19 00:00:00 | 12
28 | P3       | Wi-Fi dead zone in dispatch office   | Network        | Noah Tremblay | 2026-12-19 09:00:00 | 3
21 | P1       | Core switch sending interface alerts | Network       | Maya Chen     | 2026-12-19 10:00:00 | 2
(5 rows)

== sla_at_risk ==
Open tickets due within the next 8 hours (not yet breached) - act on these now.
id | priority | subject                             | category    | assignee      | due_at              | hours_remaining | first_response_sent
---+----------+-------------------------------------+-------------+---------------+---------------------+-----------------+--------------------
27 | P3       | App update failing on warehouse PCs | Software    | Noah Tremblay | 2026-12-19 14:00:00 | 2               | yes
22 | P2       | Payroll app login failing for HR    | Application | Priya Sharma  | 2026-12-19 15:30:00 | 3.5             | no
(2 rows)
```

That output already tells a story a support lead would act on: an unassigned laptop that won't boot is 50 hours overdue, and the payroll login ticket due in 3.5 hours hasn't even had a first response.

JSON output for piping into other tools:

```bash
python3 run_queries.py --query aging_buckets --json
```

```json
{
  "as_of": "2026-12-19 12:00:00",
  "results": {
    "aging_buckets": {
      "description": "How long open tickets have been waiting, grouped into age buckets.",
      "columns": [
        "bucket",
        "open_tickets",
        "high_priority"
      ],
      "rows": [
        {
          "bucket": "0-1 days",
          "open_tickets": 5,
          "high_priority": 3
        },
        {
          "bucket": "1-3 days",
          "open_tickets": 2,
          "high_priority": 0
        },
        {
          "bucket": "3-7 days",
          "open_tickets": 1,
          "high_priority": 0
        },
        {
          "bucket": "7+ days",
          "open_tickets": 1,
          "high_priority": 0
        }
      ]
    }
  }
}
```

Other options: `--as-of "2026-12-18 12:00:00"` re-runs the time-based reports as of another moment, and `--db demo.db` keeps the built demo database in a file (rebuilt fresh on each run) so you can open it in any SQLite tool and experiment with the queries yourself.

## Definitions worth knowing

- **Open** = `open`, `in_progress`, or `on_hold`, anything not yet resolved. On-hold tickets still age and can breach; whether they should is a policy decision, and here it's an explicit one.
- **Reopen rate** = resolved/closed tickets with `reopened_count > 0`, divided by all resolved/closed tickets in the category.
- **Response SLA %** only counts tickets that received a first response; a ticket with no response yet shows up in `sla_at_risk` instead of silently dragging the percentage.
- **Empty groups still appear** (a priority with no open tickets, an aging bucket with none) via `LEFT JOIN`, so report shape is stable week to week.
- SLA targets are **clock hours**. A production helpdesk usually counts business hours and pauses the clock on hold, see Future improvements.

## Tests

```bash
python3 -m unittest discover -s tests -v
```

25 tests: schema and seed counts, foreign-key integrity, due dates matching SLA policy, the deadline trigger, constraint rejection, hand-derived expected values for every query (breach order and overdue hours, aging buckets, weekly trend, attainment percentages), the `:as_of` window actually moving, and the CLI (`--list`, `--query`, `--json`, unknown-query error, file-database rebuild).

## Project structure

```
schema.sql            # tables, constraints, indexes, trigger, view
seed.sql              # fictional demo data (29 tickets, 3 weeks)
queries/              # one named reporting query per .sql file
  01_open_by_priority.sql
  02_open_by_category.sql
  03_sla_breaches.sql
  04_sla_at_risk.sql
  05_avg_resolution_time.sql
  06_agent_workload.sql
  07_reopen_rate.sql
  08_aging_buckets.sql
  09_csat_summary.sql
  10_weekly_trend.sql
  11_sla_attainment.sql
  12_department_summary.sql
run_queries.py        # stdlib-only runner: tables, JSON, --as-of, --db
tests/
  test_sql_support_queries.py
```

## What this demonstrates

I'm Jay Doshi, an IT support / application support job seeker in Kitchener, Ontario. My background is hands-on support work, Problem Solve at Amazon, and application support for 6+ cloud applications at Woxro, where checking ticket queues, SLA status, and recurring issue patterns was part of the job, backed by a B.Tech in Computer Science and a Conestoga College postgraduate diploma. This is a portfolio project, not a production system: the data is fictional and the scale is small. What it shows honestly is the SQL side of support work, schema design with constraints, joins and aggregation with careful denominators, CTEs, date arithmetic, parameterized queries, and tests that pin the reporting definitions down so they can't silently drift.

## Future improvements

- Business-hours SLA calculation (exclude weekends/holidays, pause on hold), which is how most real SLAs are measured.
- Median and 90th-percentile resolution time alongside the average, one 30-hour P2 skews a mean badly, as the demo data shows.
- A `ticket_events` history table for status changes, so first-response and reopen reporting come from an audit trail instead of summary columns.
- Port the queries to PostgreSQL (`date_trunc`, `FILTER (WHERE ...)`, `percentile_cont`) to show the same reports in a server database dialect.
- CSV export and a scheduled daily digest of breaches/at-risk tickets.

## License

MIT, see [LICENSE](LICENSE).
