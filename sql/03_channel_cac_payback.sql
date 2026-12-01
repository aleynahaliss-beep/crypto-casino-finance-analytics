-- =============================================================================
-- 03_channel_cac_payback.sql
-- Question: Which acquisition sources pay back, and which destroy value?
-- CAC         = acquisition cost / FTDs
--               (marketing spend for paid channels, CPA for affiliates)
-- Net contrib = contribution minus affiliate revenue share
-- LTV 6m      = net contribution in the first 6 months per FTD, measured on
--               Jan-Jun 2025 cohorts only (every one of them has 6 full months)
-- Payback     = first month in which cumulative net contribution per FTD
--               covers CAC (NULL = not paid back within the data)
-- =============================================================================

WITH src_ftd AS (
    SELECT ps.source, ps.affiliate_id, f.player_id, f.ftd_month
    FROM ftd f JOIN player_source ps USING (player_id)
),
acq_cost AS (
    -- Paid channels: marketing spend. Affiliates: CPA paid per FTD.
    SELECT channel AS source, SUM(spend_usd) AS acquisition_cost_usd FROM marketing_spend GROUP BY 1
    UNION ALL
    SELECT affiliate_name, SUM(cpa_cost_usd) FROM affiliate_costs GROUP BY 1
),
rev_share AS (
    SELECT affiliate_name AS source, month, SUM(rev_share_cost_usd) AS rev_share_usd
    FROM affiliate_costs GROUP BY ALL
),
player_net AS (
    -- Rev share is charged at affiliate level; spread it over that month's players by their NGR share.
    SELECT s.source, s.player_id, s.ftd_month, e.month,
           date_diff('month', strptime(s.ftd_month, '%Y-%m'), strptime(e.month, '%Y-%m')) AS months_since_ftd,
           e.contribution_usd
             - COALESCE(r.rev_share_usd * GREATEST(e.ngr_usd, 0)
                 / NULLIF(SUM(GREATEST(e.ngr_usd, 0)) OVER (PARTITION BY s.source, e.month), 0), 0) AS net_contribution_usd
    FROM src_ftd s
    JOIN player_month_economics e USING (player_id)
    LEFT JOIN rev_share r ON r.source = s.source AND r.month = e.month
),
summary AS (
    SELECT s.source,
           COUNT(DISTINCT s.player_id)                                            AS ftds,
           SUM(pn.net_contribution_usd)                                           AS net_contribution_usd
    FROM src_ftd s LEFT JOIN player_net pn USING (source, player_id)
    GROUP BY s.source
),
h1 AS (  -- Jan-Jun cohorts, first 6 months of life
    SELECT source,
           COUNT(DISTINCT player_id) AS h1_ftds,
           SUM(CASE WHEN months_since_ftd BETWEEN 0 AND 5 THEN net_contribution_usd ELSE 0 END) AS net_contrib_6m
    FROM player_net
    WHERE ftd_month <= '2025-06'
    GROUP BY source
),
h1_curve AS (
    SELECT source, months_since_ftd,
           SUM(SUM(net_contribution_usd)) OVER (PARTITION BY source ORDER BY months_since_ftd) AS cum_net
    FROM player_net
    WHERE ftd_month <= '2025-06' AND months_since_ftd BETWEEN 0 AND 11
    GROUP BY source, months_since_ftd
)
SELECT
    s.source,
    s.ftds,
    ROUND(a.acquisition_cost_usd)                                       AS acquisition_cost_usd,
    -- A pure revenue-share deal has no upfront cost: its cost sits in rev_share_paid_usd instead.
    ROUND(NULLIF(a.acquisition_cost_usd, 0) / s.ftds)                   AS cac_usd,
    ROUND(COALESCE((SELECT SUM(rev_share_usd) FROM rev_share r WHERE r.source = s.source), 0)) AS rev_share_paid_usd,
    ROUND(s.net_contribution_usd)                                       AS net_contribution_to_date_usd,
    ROUND(s.net_contribution_usd - a.acquisition_cost_usd)              AS profit_after_acquisition_usd,
    ROUND(h.net_contrib_6m / h.h1_ftds)                                 AS ltv_6m_per_ftd_usd,
    ROUND((h.net_contrib_6m / h.h1_ftds) / (NULLIF(a.acquisition_cost_usd, 0) / s.ftds), 2) AS ltv_6m_to_cac,
    (SELECT MIN(c.months_since_ftd) + 1 FROM h1_curve c
      WHERE c.source = s.source AND a.acquisition_cost_usd > 0
        AND c.cum_net / h.h1_ftds >= a.acquisition_cost_usd / s.ftds) AS payback_months
FROM summary s
JOIN acq_cost a USING (source)
JOIN h1 h USING (source)
ORDER BY profit_after_acquisition_usd DESC;
