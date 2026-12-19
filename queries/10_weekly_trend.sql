-- name: weekly_trend
-- description: Tickets created vs resolved per week (weeks start Monday) - is the queue growing?
WITH weeks AS (
    SELECT date(created_at, 'weekday 0', '-6 days') AS week_start FROM tickets
    UNION
    SELECT date(resolved_at, 'weekday 0', '-6 days') FROM tickets
    WHERE resolved_at IS NOT NULL
)
SELECT
    w.week_start,
    (SELECT COUNT(*) FROM tickets t
      WHERE date(t.created_at, 'weekday 0', '-6 days') = w.week_start) AS created,
    (SELECT COUNT(*) FROM tickets t
      WHERE t.resolved_at IS NOT NULL
        AND date(t.resolved_at, 'weekday 0', '-6 days') = w.week_start) AS resolved,
    (SELECT COUNT(*) FROM tickets t
      WHERE date(t.created_at, 'weekday 0', '-6 days') = w.week_start)
    -
    (SELECT COUNT(*) FROM tickets t
      WHERE t.resolved_at IS NOT NULL
        AND date(t.resolved_at, 'weekday 0', '-6 days') = w.week_start) AS net_change
FROM weeks w
ORDER BY w.week_start;
