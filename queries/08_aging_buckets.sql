-- name: aging_buckets
-- description: How long open tickets have been waiting, grouped into age buckets.
-- Every bucket is shown even when empty, so the report shape never changes.
WITH buckets (bucket, sort_order, min_days, max_days) AS (
    VALUES ('0-1 days', 1, 0, 1),
           ('1-3 days', 2, 1, 3),
           ('3-7 days', 3, 3, 7),
           ('7+ days',  4, 7, NULL)
),
open_tickets AS (
    SELECT *, julianday(:as_of) - julianday(created_at) AS age_days
    FROM tickets
    WHERE status IN ('open', 'in_progress', 'on_hold')
)
SELECT
    b.bucket,
    COUNT(t.id) AS open_tickets,
    SUM(CASE WHEN t.priority IN ('P1', 'P2') THEN 1 ELSE 0 END) AS high_priority
FROM buckets b
LEFT JOIN open_tickets t
       ON t.age_days >= b.min_days
      AND (b.max_days IS NULL OR t.age_days < b.max_days)
GROUP BY b.bucket, b.sort_order
ORDER BY b.sort_order;
