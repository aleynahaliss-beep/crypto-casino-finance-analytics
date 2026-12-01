-- =============================================================================
-- 05_payment_costs.sql
-- Question: What does it cost us to take a deposit on each network, and how
-- much would we save by steering small deposits to cheaper networks?
-- Part A: cost by network and asset.
-- Part B: what-if: ERC20 deposits under $500 move to TRC20 (USDT) or
--         Polygon (USDC) at those networks' fee levels.
-- =============================================================================

WITH by_network AS (
    SELECT network, asset,
           COUNT(*)                                   AS deposits,
           SUM(amount_usd)                            AS volume_usd,
           AVG(amount_usd)                            AS avg_deposit_usd,
           SUM(fee_usd)                               AS fees_usd
    FROM deposits
    GROUP BY ALL
),
what_if AS (
    SELECT d.network, d.asset,
           COUNT(*)                                                        AS small_erc20_deposits,
           SUM(d.fee_usd)                                                  AS current_fees_usd,
           SUM(alt.network_fee_usd + d.amount_usd * alt.psp_fee_pct)       AS fees_if_rerouted_usd
    FROM deposits d
    JOIN networks alt
      ON alt.network = CASE d.asset WHEN 'USDT' THEN 'TRC20' ELSE 'POLYGON' END
     AND alt.asset   = d.asset
    WHERE d.network = 'ERC20' AND d.amount_usd < 500
    GROUP BY ALL
)
SELECT
    'A: cost by network'                                 AS part,
    b.network, b.asset,
    b.deposits,
    ROUND(b.volume_usd)                                  AS volume_usd,
    ROUND(b.avg_deposit_usd, 2)                          AS avg_deposit_usd,
    ROUND(b.fees_usd)                                    AS fees_usd,
    ROUND(b.fees_usd / b.deposits, 2)                    AS fee_per_deposit_usd,
    ROUND(100 * b.fees_usd / b.volume_usd, 2)            AS fee_pct_of_volume,
    NULL::DOUBLE                                         AS annual_saving_usd
FROM by_network b
UNION ALL
SELECT
    'B: reroute ERC20 < $500',
    w.network, w.asset,
    w.small_erc20_deposits,
    NULL, NULL,
    ROUND(w.current_fees_usd),
    ROUND(w.current_fees_usd / w.small_erc20_deposits, 2),
    NULL,
    ROUND(w.current_fees_usd - w.fees_if_rerouted_usd)
FROM what_if w
ORDER BY part, fee_pct_of_volume DESC NULLS LAST;
