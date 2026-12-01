-- =============================================================================
-- 02_cohort_retention_ltv.sql
-- Question: How long do players stay, and how much contribution does a player
-- bring over their life?
-- Cohort = month of first deposit (FTD). Month 0 = the FTD month.
-- A player is "retained" in a month if they deposited or played that month.
-- LTV here = cumulative contribution per FTD (before acquisition cost).
-- =============================================================================

WITH activity AS (
    SELECT e.player_id, f.ftd_month AS cohort, e.month,
           date_diff('month', strptime(f.ftd_month, '%Y-%m'), strptime(e.month, '%Y-%m')) AS months_since_ftd,
           e.contribution_usd,
           (e.deposits_usd > 0 OR e.turnover_usd > 0) AS is_active
    FROM player_month_economics e
    JOIN ftd f USING (player_id)
),
cohort_size AS (
    SELECT ftd_month AS cohort, COUNT(*) AS ftds FROM ftd GROUP BY 1
),
by_month AS (
    SELECT cohort, months_since_ftd,
           COUNT(DISTINCT CASE WHEN is_active THEN player_id END) AS active_players,
           SUM(contribution_usd)                                  AS contribution_usd
    FROM activity
    WHERE months_since_ftd >= 0
    GROUP BY ALL
)
SELECT
    b.cohort,
    c.ftds,
    b.months_since_ftd,
    b.active_players,
    ROUND(100.0 * b.active_players / c.ftds, 1)                                      AS retention_pct,
    ROUND(SUM(b.contribution_usd) OVER (PARTITION BY b.cohort ORDER BY b.months_since_ftd) / c.ftds, 2)
                                                                                      AS cumulative_ltv_per_ftd_usd
FROM by_month b
JOIN cohort_size c USING (cohort)
ORDER BY b.cohort, b.months_since_ftd;
