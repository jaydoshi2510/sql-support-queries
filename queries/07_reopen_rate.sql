-- name: reopen_rate
-- description: Share of resolved/closed tickets that were reopened at least once, by category.
-- A high rate usually means fixes are not sticking or tickets close too early.
SELECT
    c.name AS category,
    COUNT(t.id) AS resolved_tickets,
    SUM(CASE WHEN t.reopened_count > 0 THEN 1 ELSE 0 END) AS reopened_tickets,
    SUM(t.reopened_count) AS total_reopens,
    CASE WHEN COUNT(t.id) = 0 THEN NULL
         ELSE ROUND(100.0 * SUM(CASE WHEN t.reopened_count > 0 THEN 1 ELSE 0 END)
                    / COUNT(t.id), 1)
    END AS reopen_rate_pct
FROM categories c
LEFT JOIN tickets t
       ON t.category_id = c.id
      AND t.status IN ('resolved', 'closed')
GROUP BY c.name
ORDER BY reopen_rate_pct DESC, category;
