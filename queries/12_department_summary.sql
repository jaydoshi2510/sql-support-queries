-- name: department_summary
-- description: Ticket volume, open and breached counts, and CSAT by requester department.
-- Department comes from the requester, not the assignee, so this shows
-- which part of the business is raising work and where it is waiting.
-- Breached means still open past the resolution deadline as of :as_of.
-- Departments are listed from the requester list, so a department with
-- no tickets still appears with zeroes instead of vanishing.
SELECT
    u.department,
    COUNT(t.id) AS total_tickets,
    SUM(CASE WHEN t.status IN ('open', 'in_progress', 'on_hold')
             THEN 1 ELSE 0 END) AS open_tickets,
    SUM(CASE WHEN t.status IN ('open', 'in_progress', 'on_hold')
              AND t.due_at < :as_of
             THEN 1 ELSE 0 END) AS breached_open,
    SUM(CASE WHEN t.status IN ('resolved', 'closed')
             THEN 1 ELSE 0 END) AS resolved_tickets,
    ROUND(AVG(t.csat_score), 2) AS avg_csat,
    COUNT(t.csat_score) AS csat_responses
FROM users u
LEFT JOIN tickets t ON t.requester_id = u.id
WHERE u.role = 'requester'
GROUP BY u.department
ORDER BY total_tickets DESC, u.department;
