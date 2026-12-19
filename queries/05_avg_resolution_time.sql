-- name: avg_resolution_time
-- description: Resolution time in hours by priority, against the SLA target.
SELECT
    t.priority,
    p.resolution_hours AS sla_target_hours,
    COUNT(*)           AS resolved_tickets,
    ROUND(AVG((julianday(t.resolved_at) - julianday(t.created_at)) * 24), 1)
                       AS avg_resolution_hours,
    ROUND(MIN((julianday(t.resolved_at) - julianday(t.created_at)) * 24), 1)
                       AS fastest_hours,
    ROUND(MAX((julianday(t.resolved_at) - julianday(t.created_at)) * 24), 1)
                       AS slowest_hours
FROM tickets t
JOIN sla_policies p ON p.priority = t.priority
WHERE t.status IN ('resolved', 'closed')
GROUP BY t.priority, p.resolution_hours
ORDER BY t.priority;
