-- =============================================================================
-- 04_bonus_economics.sql
-- Question: Are bonuses buying loyal players, or paying bonus hunters?
-- Part A: bonus cost by acquisition source.
-- Part B: bonus hunters = players whose released bonus is at least 50% of the
--         GGR they generated AND who were active for 2 months or less.
-- =============================================================================

WITH player_totals AS (
    SELECT e.player_id, ps.source,
           SUM(e.ggr_usd)        AS ggr_usd,
           SUM(e.bonus_cost_usd) AS bonus_cost_usd,
           SUM(e.deposits_usd)   AS deposits_usd,
           COUNT(DISTINCT CASE WHEN e.deposits_usd > 0 OR e.turnover_usd > 0 THEN e.month END) AS active_months
    FROM player_month_economics e
    JOIN player_source ps USING (player_id)
    GROUP BY ALL
),
flagged AS (
    SELECT *,
           (bonus_cost_usd > 0 AND bonus_cost_usd >= 0.5 * GREATEST(ggr_usd, 0) AND active_months <= 2) AS is_bonus_hunter
    FROM player_totals
),
granted AS (
    SELECT ps.source, SUM(b.bonus_amount_usd) AS granted_usd, SUM(b.released_usd) AS released_usd
    FROM bonuses b JOIN player_source ps USING (player_id)
    GROUP BY 1
)
SELECT
    f.source,
    COUNT(*)                                                                  AS depositing_players,
    ROUND(g.granted_usd)                                                      AS bonus_granted_usd,
    ROUND(g.released_usd)                                                     AS bonus_cost_usd,
    ROUND(100 * g.released_usd / g.granted_usd, 1)                            AS release_rate_pct,
    ROUND(100 * SUM(f.bonus_cost_usd) / SUM(f.ggr_usd), 1)                    AS bonus_pct_of_ggr,
    SUM(CASE WHEN f.is_bonus_hunter THEN 1 ELSE 0 END)                        AS bonus_hunters,
    ROUND(100.0 * SUM(CASE WHEN f.is_bonus_hunter THEN 1 ELSE 0 END) / COUNT(*), 1) AS bonus_hunter_pct,
    ROUND(SUM(CASE WHEN f.is_bonus_hunter THEN f.bonus_cost_usd ELSE 0 END))  AS bonus_paid_to_hunters_usd
FROM flagged f
JOIN granted g USING (source)
WHERE f.deposits_usd > 0
GROUP BY f.source, g.granted_usd, g.released_usd
ORDER BY bonus_pct_of_ggr DESC;
