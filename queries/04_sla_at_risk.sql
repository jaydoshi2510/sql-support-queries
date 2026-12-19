-- name: sla_at_risk
-- description: Open tickets due within the next 8 hours (not yet breached) - act on these now.
SELECT
    t.id,
    t.priority,
    t.subject,
    c.name        AS category,
    COALESCE(a.name, '(unassigned)') AS assignee,
    t.due_at,
    ROUND((julianday(t.due_at) - julianday(:as_of)) * 24, 1) AS hours_remaining,
    CASE WHEN t.first_response_at IS NULL THEN 'no' ELSE 'yes' END AS first_response_sent
FROM tickets t
JOIN categories c  ON c.id = t.category_id
LEFT JOIN users a  ON a.id = t.assignee_id
WHERE t.status IN ('open', 'in_progress', 'on_hold')
  AND t.due_at >= :as_of
  AND t.due_at <= datetime(:as_of, '+8 hours')
ORDER BY t.due_at;
