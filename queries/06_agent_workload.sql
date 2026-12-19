-- name: agent_workload
-- description: Per-agent open load, breached tickets, resolved volume, speed, and CSAT.
-- Agents with no tickets still appear (LEFT JOIN) so gaps are visible.
SELECT
    u.name AS agent,
    SUM(CASE WHEN t.status IN ('open', 'in_progress', 'on_hold')
             THEN 1 ELSE 0 END)                              AS open_assigned,
    SUM(CASE WHEN t.status IN ('open', 'in_progress', 'on_hold')
              AND t.due_at < :as_of THEN 1 ELSE 0 END)       AS breached_open,
    SUM(CASE WHEN t.status IN ('resolved', 'closed')
             THEN 1 ELSE 0 END)                              AS resolved_total,
    ROUND(AVG(CASE WHEN t.status IN ('resolved', 'closed')
                   THEN (julianday(t.resolved_at) - julianday(t.created_at)) * 24
              END), 1)                                       AS avg_resolution_hours,
    COUNT(t.csat_score)                                      AS csat_responses,
    ROUND(AVG(t.csat_score), 2)                              AS avg_csat
FROM users u
LEFT JOIN tickets t ON t.assignee_id = u.id
WHERE u.role = 'agent'
GROUP BY u.name
ORDER BY open_assigned DESC, agent;
