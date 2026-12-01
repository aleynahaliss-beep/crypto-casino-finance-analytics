-- =============================================================================
-- 06_onchain_reconciliation.sql
-- Question: Does every deposit credited on the platform exist on-chain, for the
-- right amount and with enough confirmations, and was every transfer that
-- reached our hot wallet credited to a player?
--
-- Matching key: tx_hash (what a block explorer shows for each transfer).
-- Status rules, in order:
--   missing_onchain            platform credited, no transaction on-chain
--   onchain_not_credited       transaction on-chain, no platform credit
--   amount_mismatch            amounts differ by more than $0.01
--   insufficient_confirmations credited before the network's required confirmations
--   matched                    everything agrees
-- Output: one row per deposit or transfer -> output/06_reconciliation_detail.csv
--         plus the summary below.
-- =============================================================================

CREATE OR REPLACE VIEW reconciliation_detail AS
SELECT
    COALESCE(d.tx_hash, o.tx_hash)                 AS tx_hash,
    COALESCE(d.network, o.network)                 AS network,
    COALESCE(d.asset, o.asset)                     AS asset,
    d.deposit_id,
    d.player_id,
    d.created_at                                   AS credited_at,
    o.block_time,
    d.amount_usd                                   AS platform_amount_usd,
    o.amount_usd                                   AS onchain_amount_usd,
    o.confirmations,
    n.required_confirmations,
    CASE
        WHEN o.tx_hash IS NULL                                  THEN 'missing_onchain'
        WHEN d.tx_hash IS NULL                                  THEN 'onchain_not_credited'
        WHEN ABS(d.amount_usd - o.amount_usd) > 0.01            THEN 'amount_mismatch'
        WHEN o.confirmations < n.required_confirmations         THEN 'insufficient_confirmations'
        ELSE 'matched'
    END                                            AS status,
    COALESCE(d.amount_usd, 0) - COALESCE(o.amount_usd, 0) AS difference_usd
FROM deposits d
FULL OUTER JOIN onchain_transactions o USING (tx_hash)
LEFT JOIN networks n
  ON n.network = COALESCE(d.network, o.network) AND n.asset = COALESCE(d.asset, o.asset);

SELECT
    status,
    COUNT(*)                                                       AS transactions,
    ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2)             AS pct_of_transactions,
    ROUND(SUM(COALESCE(platform_amount_usd, onchain_amount_usd)))  AS value_usd,
    ROUND(SUM(difference_usd))                                     AS platform_minus_onchain_usd,
    CASE status
        WHEN 'missing_onchain'            THEN 'Freeze and investigate: credit without funds (bug or fraud)'
        WHEN 'onchain_not_credited'       THEN 'Match to player and credit: complaint and chargeback risk'
        WHEN 'amount_mismatch'            THEN 'Adjust balance to on-chain amount'
        WHEN 'insufficient_confirmations' THEN 'Tighten credit rule: wait for required confirmations'
        ELSE 'No action'
    END                                                            AS action
FROM reconciliation_detail
GROUP BY status
ORDER BY CASE status WHEN 'matched' THEN 1 ELSE 0 END, value_usd DESC;
