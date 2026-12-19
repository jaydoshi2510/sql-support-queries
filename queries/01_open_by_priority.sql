-- name: open_by_priority
-- description: Open queue size by priority, with unassigned and already-breached counts.
-- "Open" = open / in_progress / on_hold (not yet resolved).
SELECT
    p.priority,
    COUNT(t.id)                                              AS open_tickets,
    SUM(CASE WHEN t.assignee_id IS NULL THEN 1 ELSE 0 END)   AS unassigned,
    SUM(CASE WHEN t.due_at < :as_of THEN 1 ELSE 0 END)       AS breached,
    MIN(t.created_at)                                        AS oldest_opened
FROM sla_policies p
LEFT JOIN tickets t
       ON t.priority = p.priority
      AND t.status IN ('open', 'in_progress', 'on_hold')
GROUP BY p.priority
ORDER BY p.priority;
