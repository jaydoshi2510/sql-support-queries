-- name: open_by_category
-- description: Open queue by category, so recurring problem areas stand out.
SELECT
    c.name                                                   AS category,
    COUNT(t.id)                                              AS open_tickets,
    SUM(CASE WHEN t.priority IN ('P1', 'P2') THEN 1 ELSE 0 END) AS high_priority,
    SUM(CASE WHEN t.due_at < :as_of THEN 1 ELSE 0 END)       AS breached,
    ROUND(AVG((julianday(:as_of) - julianday(t.created_at)) * 24), 1)
                                                             AS avg_age_hours
FROM categories c
LEFT JOIN tickets t
       ON t.category_id = c.id
      AND t.status IN ('open', 'in_progress', 'on_hold')
GROUP BY c.name
ORDER BY open_tickets DESC, category;
