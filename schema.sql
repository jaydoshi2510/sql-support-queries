-- Helpdesk reporting schema (SQLite dialect).
--
-- Design notes:
--   * One row per ticket; requesters and agents share the `users` table and
--     are separated by `role`, which keeps joins simple for reporting.
--   * SLA targets live in `sla_policies` (one row per priority) instead of
--     being hard-coded in every query, so a policy change is a data change.
--   * `tickets.due_at` is stored (not computed on the fly) because in a real
--     helpdesk the deadline is fixed at creation time from the policy then
--     in force. A trigger fills it in when an insert leaves it NULL.
--   * Timestamps are ISO-8601 text ('YYYY-MM-DD HH:MM:SS'), which sorts and
--     compares correctly as text and works with SQLite's date functions.
--   * Foreign keys are enforced when the connection enables them
--     (PRAGMA foreign_keys = ON); the Python runner does this.

PRAGMA foreign_keys = ON;

CREATE TABLE users (
    id         INTEGER PRIMARY KEY,
    name       TEXT NOT NULL,
    email      TEXT NOT NULL UNIQUE,
    role       TEXT NOT NULL CHECK (role IN ('requester', 'agent', 'admin')),
    department TEXT,
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE categories (
    id          INTEGER PRIMARY KEY,
    name        TEXT NOT NULL UNIQUE,
    description TEXT
);

CREATE TABLE sla_policies (
    priority         TEXT PRIMARY KEY CHECK (priority IN ('P1', 'P2', 'P3', 'P4')),
    response_hours   REAL NOT NULL CHECK (response_hours > 0),
    resolution_hours REAL NOT NULL CHECK (resolution_hours > 0),
    description      TEXT
);

CREATE TABLE tickets (
    id                INTEGER PRIMARY KEY,
    subject           TEXT NOT NULL,
    description       TEXT,
    requester_id      INTEGER NOT NULL REFERENCES users (id),
    assignee_id       INTEGER REFERENCES users (id),  -- NULL = unassigned
    category_id       INTEGER NOT NULL REFERENCES categories (id),
    priority          TEXT NOT NULL REFERENCES sla_policies (priority),
    status            TEXT NOT NULL DEFAULT 'open'
                      CHECK (status IN ('open', 'in_progress', 'on_hold',
                                        'resolved', 'closed')),
    created_at        TEXT NOT NULL,
    first_response_at TEXT,
    resolved_at       TEXT,
    closed_at         TEXT,
    due_at            TEXT,  -- resolution deadline; trigger fills if NULL
    reopened_count    INTEGER NOT NULL DEFAULT 0 CHECK (reopened_count >= 0),
    csat_score        INTEGER CHECK (csat_score BETWEEN 1 AND 5),  -- NULL = no survey
    CHECK (first_response_at IS NULL OR first_response_at >= created_at),
    CHECK (resolved_at IS NULL OR resolved_at >= created_at),
    CHECK (closed_at IS NULL OR resolved_at IS NULL OR closed_at >= resolved_at),
    CHECK (status NOT IN ('resolved', 'closed') OR resolved_at IS NOT NULL)
);

-- Indexes matched to the reporting queries in queries/:
-- queue views filter by status, SLA reports by due_at, trend reports by date.
CREATE INDEX idx_tickets_status_priority ON tickets (status, priority);
CREATE INDEX idx_tickets_assignee_status ON tickets (assignee_id, status);
CREATE INDEX idx_tickets_category        ON tickets (category_id);
CREATE INDEX idx_tickets_created_at      ON tickets (created_at);
CREATE INDEX idx_tickets_due_at          ON tickets (due_at);

-- Fill in the resolution deadline from the SLA policy when not supplied.
CREATE TRIGGER trg_tickets_set_due_at
AFTER INSERT ON tickets
WHEN NEW.due_at IS NULL
BEGIN
    UPDATE tickets
    SET due_at = datetime(NEW.created_at,
                          '+' || (SELECT resolution_hours FROM sla_policies
                                  WHERE priority = NEW.priority) || ' hours')
    WHERE id = NEW.id;
END;

-- Convenience view: the open queue with human-readable names.
-- ("Open" throughout this project = open / in_progress / on_hold,
--  i.e. not yet resolved.)
CREATE VIEW v_open_tickets AS
SELECT
    t.id,
    t.subject,
    t.priority,
    t.status,
    c.name  AS category,
    r.name  AS requester,
    a.name  AS assignee,
    t.created_at,
    t.due_at,
    t.reopened_count
FROM tickets t
JOIN categories c ON c.id = t.category_id
JOIN users r      ON r.id = t.requester_id
LEFT JOIN users a ON a.id = t.assignee_id
WHERE t.status IN ('open', 'in_progress', 'on_hold');
