-- name: sla_attainment
-- description: % of resolved tickets meeting response and resolution SLA, by priority.
-- Response % only counts tickets that received a first response.
SELECT
    t.priority,
    COUNT(*) AS resolved_tickets,
    ROUND(AVG((julianday(t.first_response_at) - julianday(t.created_at)) * 24), 1)
        AS avg_first_response_hours,
    ROUND(100.0 * SUM(CASE
              WHEN t.first_response_at IS NOT NULL
               AND (julianday(t.first_response_at) - julianday(t.created_at)) * 24
                   <= p.response_hours
              THEN 1 ELSE 0 END)
          / NULLIF(COUNT(t.first_response_at), 0), 1) AS response_sla_pct,
    ROUND(100.0 * SUM(CASE WHEN t.resolved_at <= t.due_at THEN 1 ELSE 0 END)
          / COUNT(*), 1) AS resolution_sla_pct
FROM tickets t
JOIN sla_policies p ON p.priority = t.priority
WHERE t.status IN ('resolved', 'closed')
GROUP BY t.priority
ORDER BY t.priority;
