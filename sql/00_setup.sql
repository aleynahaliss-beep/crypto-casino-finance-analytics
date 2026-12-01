-- =============================================================================
-- 00_setup.sql
-- Loads the raw CSV files and builds one shared, auditable view:
-- player_month_economics = every player's P&L for every month they were active.
-- All later analyses read from this view, so every number ties back to the
-- same definitions.
--
-- Definitions
--   GGR            = turnover - payouts (what the casino keeps from bets)
--   Bonus cost     = bonus money released to the player as withdrawable cash
--   NGR            = GGR - bonus cost
--   Provider fees  = each game provider's % of the GGR it generated
--   Payment fees   = network fees + PSP fees on deposits and withdrawals
--   Contribution   = NGR - provider fees - payment fees
--                    (before acquisition cost: marketing spend, CPA, rev share)
-- =============================================================================

CREATE OR REPLACE TABLE players              AS SELECT * FROM read_csv_auto('data/players.csv');
CREATE OR REPLACE TABLE affiliates           AS SELECT * FROM read_csv_auto('data/affiliates.csv');
CREATE OR REPLACE TABLE deposits             AS SELECT * FROM read_csv_auto('data/deposits.csv');
CREATE OR REPLACE TABLE withdrawals          AS SELECT * FROM read_csv_auto('data/withdrawals.csv');
CREATE OR REPLACE TABLE game_activity        AS SELECT * FROM read_csv_auto('data/game_activity.csv');
CREATE OR REPLACE TABLE game_providers       AS SELECT * FROM read_csv_auto('data/game_providers.csv');
CREATE OR REPLACE TABLE bonuses              AS SELECT * FROM read_csv_auto('data/bonuses.csv');
CREATE OR REPLACE TABLE marketing_spend      AS SELECT * FROM read_csv_auto('data/marketing_spend.csv');
CREATE OR REPLACE TABLE networks             AS SELECT * FROM read_csv_auto('data/networks.csv');
CREATE OR REPLACE TABLE onchain_transactions AS SELECT * FROM read_csv_auto('data/onchain_transactions.csv');
CREATE OR REPLACE TABLE budget               AS SELECT * FROM read_csv_auto('data/budget.csv');

-- Acquisition source: the affiliate for affiliate traffic, otherwise the channel.
CREATE OR REPLACE VIEW player_source AS
SELECT
    p.player_id,
    p.country,
    p.channel,
    p.affiliate_id,
    COALESCE(a.affiliate_name, p.channel) AS source
FROM players p
LEFT JOIN affiliates a USING (affiliate_id);

-- First-time deposit (FTD): the month a player became a paying customer.
CREATE OR REPLACE VIEW ftd AS
SELECT player_id, MIN(created_at) AS ftd_at, strftime(MIN(created_at), '%Y-%m') AS ftd_month
FROM deposits
GROUP BY player_id;

CREATE OR REPLACE VIEW player_month_economics AS
WITH dep AS (
    SELECT player_id, strftime(created_at, '%Y-%m') AS month,
           SUM(amount_usd) AS deposits_usd, COUNT(*) AS deposit_count, SUM(fee_usd) AS deposit_fees_usd
    FROM deposits GROUP BY ALL
),
wd AS (
    SELECT player_id, strftime(created_at, '%Y-%m') AS month,
           SUM(amount_usd) AS withdrawals_usd, SUM(network_fee_usd) AS withdrawal_fees_usd
    FROM withdrawals GROUP BY ALL
),
game AS (
    SELECT g.player_id, CAST(g.month AS VARCHAR) AS month,
           SUM(g.turnover_usd)                                    AS turnover_usd,
           SUM(g.turnover_usd - g.payout_usd)                     AS ggr_usd,
           SUM((g.turnover_usd - g.payout_usd) * pr.fee_pct_of_ggr) AS provider_fees_usd
    FROM game_activity g JOIN game_providers pr USING (provider)
    GROUP BY ALL
),
bon AS (
    SELECT player_id, strftime(granted_at, '%Y-%m') AS month, SUM(released_usd) AS bonus_cost_usd
    FROM bonuses GROUP BY ALL
),
keys AS (
    SELECT player_id, month FROM dep
    UNION SELECT player_id, month FROM wd
    UNION SELECT player_id, month FROM game
    UNION SELECT player_id, month FROM bon
)
SELECT
    k.player_id,
    k.month,
    COALESCE(dep.deposits_usd, 0)                                            AS deposits_usd,
    COALESCE(dep.deposit_count, 0)                                           AS deposit_count,
    COALESCE(wd.withdrawals_usd, 0)                                          AS withdrawals_usd,
    COALESCE(game.turnover_usd, 0)                                           AS turnover_usd,
    COALESCE(game.ggr_usd, 0)                                                AS ggr_usd,
    COALESCE(bon.bonus_cost_usd, 0)                                          AS bonus_cost_usd,
    COALESCE(game.ggr_usd, 0) - COALESCE(bon.bonus_cost_usd, 0)              AS ngr_usd,
    COALESCE(game.provider_fees_usd, 0)                                      AS provider_fees_usd,
    COALESCE(dep.deposit_fees_usd, 0) + COALESCE(wd.withdrawal_fees_usd, 0)  AS payment_fees_usd,
    COALESCE(game.ggr_usd, 0) - COALESCE(bon.bonus_cost_usd, 0)
      - COALESCE(game.provider_fees_usd, 0)
      - COALESCE(dep.deposit_fees_usd, 0) - COALESCE(wd.withdrawal_fees_usd, 0) AS contribution_usd
FROM keys k
LEFT JOIN dep  USING (player_id, month)
LEFT JOIN wd   USING (player_id, month)
LEFT JOIN game USING (player_id, month)
LEFT JOIN bon  USING (player_id, month);

-- Affiliate cost per month: CPA on each new FTD + revenue share on positive NGR.
CREATE OR REPLACE VIEW affiliate_costs AS
WITH ftds AS (
    SELECT ps.affiliate_id, f.ftd_month AS month, COUNT(*) AS ftd_count
    FROM ftd f JOIN player_source ps USING (player_id)
    WHERE ps.affiliate_id IS NOT NULL GROUP BY ALL
),
ngr AS (
    SELECT ps.affiliate_id, e.month, SUM(e.ngr_usd) AS ngr_usd
    FROM player_month_economics e JOIN player_source ps USING (player_id)
    WHERE ps.affiliate_id IS NOT NULL GROUP BY ALL
),
months AS (
    SELECT affiliate_id, month FROM ftds UNION SELECT affiliate_id, month FROM ngr
)
SELECT
    a.affiliate_id,
    a.affiliate_name,
    m.month,
    COALESCE(f.ftd_count, 0) * a.cpa_usd                  AS cpa_cost_usd,
    GREATEST(COALESCE(n.ngr_usd, 0), 0) * a.rev_share_pct AS rev_share_cost_usd
FROM months m
JOIN affiliates a USING (affiliate_id)
LEFT JOIN ftds f USING (affiliate_id, month)
LEFT JOIN ngr  n USING (affiliate_id, month);
