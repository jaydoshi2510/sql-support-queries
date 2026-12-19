-- name: csat_summary
-- description: Customer satisfaction (1-5) by category, with survey response counts.
-- Only resolved/closed tickets can have a score; NULL means no survey returned.
SELECT
    c.name AS category,
    COUNT(t.id)        AS resolved_tickets,
    COUNT(t.csat_score) AS survey_responses,
    ROUND(AVG(t.csat_score), 2) AS avg_csat,
    CASE WHEN COUNT(t.csat_score) = 0 THEN NULL
         ELSE ROUND(100.0 * SUM(CASE WHEN t.csat_score >= 4 THEN 1 ELSE 0 END)
                    / COUNT(t.csat_score), 1)
    END AS pct_satisfied_4_or_5
FROM categories c
LEFT JOIN tickets t
       ON t.category_id = c.id
      AND t.status IN ('resolved', 'closed')
GROUP BY c.name
ORDER BY avg_csat DESC, category;
