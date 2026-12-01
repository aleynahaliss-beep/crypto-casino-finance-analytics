-- =============================================================================
-- 01_monthly_pnl.sql
-- Question: How does a dollar of deposits turn into profit, month by month?
-- Walks the P&L from deposits down to contribution after acquisition cost.
-- =============================================================================

WITH econ AS (
    SELECT month,
           SUM(deposits_usd)      AS deposits_usd,
           SUM(ggr_usd)           AS ggr_usd,
           SUM(bonus_cost_usd)    AS bonus_cost_usd,
           SUM(ngr_usd)           AS ngr_usd,
           SUM(provider_fees_usd) AS provider_fees_usd,
           SUM(payment_fees_usd)  AS payment_fees_usd,
           SUM(contribution_usd)  AS contribution_usd
    FROM player_month_economics
    GROUP BY month
),
mkt AS (
    SELECT CAST(month AS VARCHAR) AS month, SUM(spend_usd) AS marketing_spend_usd
    FROM marketing_spend GROUP BY ALL
),
aff AS (
    SELECT month, SUM(cpa_cost_usd) AS affiliate_cpa_usd, SUM(rev_share_cost_usd) AS affiliate_rev_share_usd
    FROM affiliate_costs GROUP BY month
)
SELECT
    e.month,
    ROUND(e.deposits_usd)                                         AS deposits_usd,
    ROUND(e.ggr_usd)                                              AS ggr_usd,
    ROUND(100 * e.ggr_usd / e.deposits_usd, 1)                    AS ggr_pct_of_deposits,
    ROUND(e.bonus_cost_usd)                                       AS bonus_cost_usd,
    ROUND(100 * e.bonus_cost_usd / e.ggr_usd, 1)                  AS bonus_pct_of_ggr,
    ROUND(e.ngr_usd)                                              AS ngr_usd,
    ROUND(e.provider_fees_usd)                                    AS provider_fees_usd,
    ROUND(e.payment_fees_usd)                                     AS payment_fees_usd,
    ROUND(e.contribution_usd)                                     AS contribution_usd,
    ROUND(100 * e.contribution_usd / e.ngr_usd, 1)                AS contribution_margin_pct,
    ROUND(COALESCE(m.marketing_spend_usd, 0))                     AS marketing_spend_usd,
    ROUND(COALESCE(a.affiliate_cpa_usd, 0))                       AS affiliate_cpa_usd,
    ROUND(COALESCE(a.affiliate_rev_share_usd, 0))                 AS affiliate_rev_share_usd,
    ROUND(e.contribution_usd - COALESCE(m.marketing_spend_usd, 0)
          - COALESCE(a.affiliate_cpa_usd, 0) - COALESCE(a.affiliate_rev_share_usd, 0)) AS contribution_after_acquisition_usd
FROM econ e
LEFT JOIN mkt m USING (month)
LEFT JOIN aff a USING (month)
ORDER BY e.month;
