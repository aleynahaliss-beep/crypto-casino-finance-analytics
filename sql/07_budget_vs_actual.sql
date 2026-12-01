-- =============================================================================
-- 07_budget_vs_actual.sql
-- Question: Where did we miss or beat the plan, and why?
-- Compares actuals with the budget by quarter and country, then splits the
-- deposit variance into:
--   volume effect = (actual depositors - plan depositors) x plan deposit per depositor
--   value effect  = (actual - plan deposit per depositor)  x actual depositors
-- Volume effect + value effect = total deposit variance.
-- Note: active depositors are counted per month and summed over the quarter.
-- =============================================================================

WITH actual_month AS (
    SELECT e.month, ps.country,
           SUM(e.deposits_usd)                                   AS deposits_usd,
           COUNT(DISTINCT CASE WHEN e.deposits_usd > 0 THEN e.player_id END) AS active_depositors,
           SUM(e.ngr_usd)                                        AS ngr_usd
    FROM player_month_economics e JOIN player_source ps USING (player_id)
    GROUP BY ALL
),
actual_ftd AS (
    SELECT f.ftd_month AS month, ps.country, COUNT(*) AS ftd_count
    FROM ftd f JOIN player_source ps USING (player_id) GROUP BY ALL
),
actual AS (
    SELECT a.month, a.country, a.deposits_usd, a.active_depositors, a.ngr_usd,
           COALESCE(f.ftd_count, 0) AS ftd_count
    FROM actual_month a LEFT JOIN actual_ftd f USING (month, country)
),
plan AS (
    PIVOT (SELECT CAST(month AS VARCHAR) AS month, country, metric, plan_value FROM budget)
    ON metric USING SUM(plan_value)
),
quarterly AS (
    SELECT
        CONCAT('2025-Q', CAST(CEIL(CAST(RIGHT(a.month, 2) AS INT) / 3.0) AS INT)) AS quarter,
        a.country,
        SUM(a.deposits_usd)       AS act_deposits,   SUM(p.deposits_usd)       AS plan_deposits,
        SUM(a.active_depositors)  AS act_depositors, SUM(p.active_depositors)  AS plan_depositors,
        SUM(a.ngr_usd)            AS act_ngr,        SUM(p.ngr_usd)            AS plan_ngr,
        SUM(a.ftd_count)          AS act_ftd,        SUM(p.ftd_count)          AS plan_ftd
    FROM actual a JOIN plan p USING (month, country)
    GROUP BY ALL
)
SELECT
    quarter,
    country,
    ROUND(act_deposits)                                                    AS actual_deposits_usd,
    ROUND(plan_deposits)                                                   AS plan_deposits_usd,
    ROUND(act_deposits - plan_deposits)                                    AS deposit_variance_usd,
    ROUND(100 * (act_deposits - plan_deposits) / plan_deposits, 1)         AS deposit_variance_pct,
    ROUND((act_depositors - plan_depositors) * (plan_deposits / plan_depositors))            AS volume_effect_usd,
    ROUND((act_deposits / act_depositors - plan_deposits / plan_depositors) * act_depositors) AS value_effect_usd,
    act_ftd                                                                AS actual_ftds,
    ROUND(plan_ftd)                                                        AS plan_ftds,
    ROUND(act_ngr)                                                         AS actual_ngr_usd,
    ROUND(plan_ngr)                                                        AS plan_ngr_usd,
    ROUND(100 * (act_ngr - plan_ngr) / plan_ngr, 1)                        AS ngr_variance_pct
FROM quarterly
ORDER BY quarter, deposit_variance_usd;
