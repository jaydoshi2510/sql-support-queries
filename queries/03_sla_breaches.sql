-- name: sla_breaches
-- description: Open tickets past their resolution deadline, worst first.
SELECT
    t.id,
    t.priority,
    t.subject,
    c.name        AS category,
    COALESCE(a.name, '(unassigned)') AS assignee,
    t.due_at,
    ROUND((julianday(:as_of) - julianday(t.due_at)) * 24, 1) AS hours_overdue
FROM tickets t
JOIN categories c  ON c.id = t.category_id
LEFT JOIN users a  ON a.id = t.assignee_id
WHERE t.status IN ('open', 'in_progress', 'on_hold')
  AND t.due_at < :as_of
ORDER BY hours_overdue DESC;
