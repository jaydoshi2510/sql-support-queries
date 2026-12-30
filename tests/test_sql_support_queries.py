"""Tests for the schema, seed data, reporting queries, and CLI runner.

Run from the project root:  python3 -m unittest discover -s tests -v
Expected values below are derived by hand from seed.sql as of
2026-12-19 12:00:00 (the demo "now"), not copied from query output.
"""

import io
import json
import sqlite3
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))

import run_queries
from run_queries import DEFAULT_AS_OF, build_db, load_queries, run_query

EXPECTED_QUERIES = [
    "open_by_priority", "open_by_category", "sla_breaches", "sla_at_risk",
    "avg_resolution_time", "agent_workload", "reopen_rate", "aging_buckets",
    "csat_summary", "weekly_trend", "sla_attainment",
    "department_summary",
]


class DemoDbTestCase(unittest.TestCase):
    def setUp(self):
        self.conn = build_db()
        self.queries = {q.name: q for q in load_queries()}

    def tearDown(self):
        self.conn.close()

    def run_named(self, name, as_of=DEFAULT_AS_OF):
        result = run_query(self.conn, self.queries[name], as_of)
        return [dict(zip(result.columns, row)) for row in result.rows]

    def scalar(self, sql):
        return self.conn.execute(sql).fetchone()[0]


class TestSchemaAndSeed(DemoDbTestCase):
    def test_seed_counts(self):
        self.assertEqual(self.scalar("SELECT COUNT(*) FROM users"), 12)
        self.assertEqual(
            self.scalar("SELECT COUNT(*) FROM users WHERE role='agent'"), 4)
        self.assertEqual(self.scalar("SELECT COUNT(*) FROM categories"), 7)
        self.assertEqual(self.scalar("SELECT COUNT(*) FROM sla_policies"), 4)
        self.assertEqual(self.scalar("SELECT COUNT(*) FROM tickets"), 29)
        self.assertEqual(
            self.scalar("SELECT COUNT(*) FROM tickets WHERE status IN "
                        "('open','in_progress','on_hold')"), 9)
        self.assertEqual(
            self.scalar("SELECT COUNT(*) FROM tickets WHERE status IN "
                        "('resolved','closed')"), 20)
        self.assertEqual(
            self.scalar("SELECT COUNT(*) FROM tickets "
                        "WHERE assignee_id IS NULL"), 2)

    def test_foreign_keys_intact(self):
        self.assertEqual(
            self.conn.execute("PRAGMA foreign_key_check").fetchall(), [])

    def test_due_dates_match_sla_policy(self):
        # Every seeded due_at = created_at + the priority's resolution hours.
        mismatches = self.scalar(
            "SELECT COUNT(*) FROM tickets t "
            "JOIN sla_policies p ON p.priority = t.priority "
            "WHERE t.due_at != datetime(t.created_at, "
            "'+' || p.resolution_hours || ' hours')")
        self.assertEqual(mismatches, 0)

    def test_trigger_fills_due_at_when_omitted(self):
        self.conn.execute(
            "INSERT INTO tickets (subject, requester_id, category_id, "
            "priority, created_at) VALUES ('New issue', 5, 1, 'P2', "
            "'2026-12-19 12:00:00')")
        due = self.scalar(
            "SELECT due_at FROM tickets WHERE subject = 'New issue'")
        self.assertEqual(due, "2026-12-19 20:00:00")  # P2 = 8 hours

    def test_constraints_reject_bad_data(self):
        with self.assertRaises(sqlite3.IntegrityError):  # CSAT out of range
            self.conn.execute(
                "INSERT INTO tickets (subject, requester_id, category_id, "
                "priority, created_at, csat_score) VALUES "
                "('Bad', 5, 1, 'P3', '2026-12-19 12:00:00', 9)")
        with self.assertRaises(sqlite3.IntegrityError):  # unknown requester
            self.conn.execute(
                "INSERT INTO tickets (subject, requester_id, category_id, "
                "priority, created_at) VALUES "
                "('Bad', 999, 1, 'P3', '2026-12-19 12:00:00')")
        with self.assertRaises(sqlite3.IntegrityError):  # resolved, no date
            self.conn.execute(
                "INSERT INTO tickets (subject, requester_id, category_id, "
                "priority, status, created_at) VALUES "
                "('Bad', 5, 1, 'P3', 'resolved', '2026-12-19 12:00:00')")

    def test_open_tickets_view(self):
        self.assertEqual(self.scalar("SELECT COUNT(*) FROM v_open_tickets"), 9)
        unassigned = self.conn.execute(
            "SELECT id FROM v_open_tickets WHERE assignee IS NULL "
            "ORDER BY id").fetchall()
        self.assertEqual([r[0] for r in unassigned], [24, 26])


class TestQueries(DemoDbTestCase):
    def test_all_queries_load_in_order(self):
        self.assertEqual([q.name for q in load_queries()], EXPECTED_QUERIES)
        for q in load_queries():
            self.assertTrue(q.description, q.name)

    def test_open_by_priority(self):
        rows = self.run_named("open_by_priority")
        self.assertEqual(
            [(r["priority"], r["open_tickets"], r["unassigned"], r["breached"])
             for r in rows],
            [("P1", 1, 0, 1), ("P2", 2, 0, 1),
             ("P3", 4, 1, 3), ("P4", 2, 1, 0)])

    def test_sla_breaches_worst_first(self):
        rows = self.run_named("sla_breaches")
        self.assertEqual([r["id"] for r in rows], [25, 24, 23, 28, 21])
        self.assertEqual([r["hours_overdue"] for r in rows],
                         [147.0, 50.0, 12.0, 3.0, 2.0])
        self.assertEqual(rows[1]["assignee"], "(unassigned)")

    def test_sla_at_risk(self):
        rows = self.run_named("sla_at_risk")
        self.assertEqual([r["id"] for r in rows], [27, 22])
        self.assertEqual([r["hours_remaining"] for r in rows], [2.0, 3.5])
        # Ticket 22 has had no first response yet - the one to chase.
        self.assertEqual(rows[1]["first_response_sent"], "no")

    def test_as_of_parameter_moves_the_window(self):
        # A day earlier, only the two long-overdue tickets are breached;
        # tickets 21/23/28 breach during 19 Dec itself.
        rows = self.run_named("sla_breaches", as_of="2026-12-18 12:00:00")
        self.assertEqual([r["id"] for r in rows], [25, 24])

    def test_avg_resolution_time(self):
        rows = {r["priority"]: r for r in self.run_named("avg_resolution_time")}
        self.assertEqual(rows["P1"]["resolved_tickets"], 2)
        self.assertEqual(rows["P1"]["avg_resolution_hours"], 3.3)   # (3+3.5)/2
        self.assertEqual(rows["P2"]["avg_resolution_hours"], 11.4)  # incl. 30h outlier
        self.assertEqual(rows["P2"]["slowest_hours"], 30.0)
        self.assertEqual(rows["P4"]["avg_resolution_hours"], 41.6)

    def test_agent_workload(self):
        rows = {r["agent"]: r for r in self.run_named("agent_workload")}
        self.assertEqual(set(rows), {"Maya Chen", "Liam Doyle",
                                     "Priya Sharma", "Noah Tremblay"})
        self.assertEqual(rows["Liam Doyle"]["open_assigned"], 2)
        self.assertEqual(rows["Liam Doyle"]["resolved_total"], 6)
        self.assertEqual(rows["Maya Chen"]["open_assigned"], 1)
        self.assertEqual(rows["Maya Chen"]["breached_open"], 1)
        # Open assigned across agents + 2 unassigned = 9 open tickets.
        self.assertEqual(sum(r["open_assigned"] for r in rows.values()), 7)

    def test_reopen_rate(self):
        rows = self.run_named("reopen_rate")
        total_resolved = sum(r["resolved_tickets"] for r in rows)
        total_reopened = sum(r["reopened_tickets"] for r in rows)
        self.assertEqual((total_resolved, total_reopened), (20, 3))
        by_cat = {r["category"]: r for r in rows}
        self.assertEqual(by_cat["Application"]["reopen_rate_pct"], 33.3)
        self.assertEqual(by_cat["Email"]["reopen_rate_pct"], 0.0)

    def test_aging_buckets(self):
        rows = self.run_named("aging_buckets")
        self.assertEqual(
            [(r["bucket"], r["open_tickets"], r["high_priority"]) for r in rows],
            [("0-1 days", 5, 3), ("1-3 days", 2, 0),
             ("3-7 days", 1, 0), ("7+ days", 1, 0)])

    def test_csat_summary(self):
        rows = {r["category"]: r for r in self.run_named("csat_summary")}
        self.assertEqual(rows["Account"]["avg_csat"], 5.0)
        self.assertEqual(rows["Hardware"]["survey_responses"], 3)
        self.assertEqual(rows["Hardware"]["pct_satisfied_4_or_5"], 66.7)
        self.assertEqual(rows["Software"]["avg_csat"], 3.0)

    def test_weekly_trend(self):
        rows = self.run_named("weekly_trend")
        self.assertEqual(
            [(r["week_start"], r["created"], r["resolved"], r["net_change"])
             for r in rows],
            [("2026-11-30", 8, 8, 0),
             ("2026-12-07", 9, 8, 1),
             ("2026-12-14", 12, 4, 8)])

    def test_sla_attainment(self):
        rows = {r["priority"]: r for r in self.run_named("sla_attainment")}
        self.assertEqual(rows["P1"]["resolution_sla_pct"], 100.0)
        self.assertEqual(rows["P2"]["resolution_sla_pct"], 60.0)   # 3 of 5
        self.assertEqual(rows["P3"]["response_sla_pct"], 87.5)     # 7 of 8
        self.assertEqual(rows["P3"]["resolution_sla_pct"], 87.5)
    def test_department_summary(self):
        rows = self.run_named("department_summary")
        # Sorted by volume, then department name for ties.
        self.assertEqual(
            [(r["department"], r["total_tickets"], r["open_tickets"],
              r["breached_open"], r["resolved_tickets"]) for r in rows],
            [("Finance", 7, 2, 2, 5),
             ("Operations", 7, 2, 0, 5),
             ("Sales", 7, 2, 1, 5),
             ("Human Resources", 4, 2, 1, 2),
             ("Warehouse", 4, 1, 1, 3)])
        by_dept = {r["department"]: r for r in rows}
        self.assertEqual(by_dept["Finance"]["avg_csat"], 4.6)
        self.assertEqual(by_dept["Sales"]["csat_responses"], 3)
        # Every ticket belongs to exactly one requester department.
        self.assertEqual(sum(r["total_tickets"] for r in rows), 29)
        self.assertEqual(sum(r["breached_open"] for r in rows), 5)


class TestCli(unittest.TestCase):
    def run_cli(self, argv):
        out, err = io.StringIO(), io.StringIO()
        with redirect_stdout(out), redirect_stderr(err):
            code = run_queries.main(argv)
        return code, out.getvalue(), err.getvalue()

    def test_list(self):
        code, out, _ = self.run_cli(["--list"])
        self.assertEqual(code, 0)
        for name in EXPECTED_QUERIES:
            self.assertIn(name, out)

    def test_single_query_table(self):
        code, out, _ = self.run_cli(["--query", "sla_breaches"])
        self.assertEqual(code, 0)
        self.assertIn("== sla_breaches ==", out)
        self.assertIn("Outlook search returns no results", out)
        self.assertIn("(5 rows)", out)

    def test_query_flag_is_repeatable_and_comma_separated(self):
        code, out, _ = self.run_cli(
            ["--query", "aging_buckets,weekly_trend",
             "--query", "sla_at_risk"])
        self.assertEqual(code, 0)
        for name in ("aging_buckets", "weekly_trend", "sla_at_risk"):
            self.assertIn(f"== {name} ==", out)

    def test_json_output(self):
        code, out, _ = self.run_cli(["--query", "aging_buckets", "--json"])
        self.assertEqual(code, 0)
        payload = json.loads(out)
        self.assertEqual(payload["as_of"], DEFAULT_AS_OF)
        rows = payload["results"]["aging_buckets"]["rows"]
        self.assertEqual(rows[0], {"bucket": "0-1 days", "open_tickets": 5,
                                   "high_priority": 3})

    def test_unknown_query_fails_with_options(self):
        code, _, err = self.run_cli(["--query", "nope"])
        self.assertEqual(code, 2)
        self.assertIn("unknown query: nope", err)
        self.assertIn("sla_breaches", err)

    def test_file_db_can_be_rebuilt(self):
        with tempfile.TemporaryDirectory() as tmp:
            db = str(Path(tmp) / "demo.db")
            for _ in range(2):  # second run rebuilds instead of erroring
                code, out, _ = self.run_cli(
                    ["--db", db, "--query", "open_by_priority"])
                self.assertEqual(code, 0)
            self.assertIn("P1", out)


if __name__ == "__main__":
    unittest.main()
