"""
Generate a synthetic dataset for a crypto-first online casino (Jan-Dec 2025).

All data is fictional. It is built to behave like a real crypto casino so the
SQL analyses have something realistic to find:
  - players arrive through affiliates, paid social, influencers and SEO
  - deposits come in USDT / USDC / BTC over TRC20, ERC20, Polygon and Bitcoin
  - game activity is split into slots and live casino with different house edges
  - one affiliate sends bonus hunters, one network is expensive, a small share
    of deposits does not reconcile to the blockchain, and Brazil's paid
    campaign pauses in Q3 (so actuals fall short of budget there)

Run:  python scripts/generate_data.py      -> writes CSV files to data/
"""

from pathlib import Path
import hashlib

import numpy as np
import pandas as pd

OUT = Path(__file__).resolve().parent.parent / "data"
MONTHS = pd.period_range("2025-01", "2025-12", freq="M")

COUNTRIES = {
    # country: (share of registrations, avg deposit USD, deposit lognormal sigma)
    "BR": (0.28, 85, 0.9),
    "TR": (0.22, 110, 0.9),
    "IN": (0.18, 55, 0.8),
    "CA": (0.12, 160, 1.0),
    "DE": (0.10, 140, 1.0),
    "JP": (0.10, 150, 1.0),
}

CHANNELS = {
    # channel: (share of registrations, FTD rate, monthly churn, deposits/month, bonus appetite)
    "affiliate": (0.45, None, None, None, None),  # set per affiliate below
    "paid_social": (0.25, 0.38, 0.30, 2.6, 0.12),
    "influencer": (0.15, 0.42, 0.26, 2.8, 0.10),
    "seo_organic": (0.15, 0.50, 0.18, 3.0, 0.06),
}

AFFILIATES = pd.DataFrame(
    [
        # id, name, deal_type, cpa_usd, rev_share_pct, share of affiliate traffic, FTD rate, churn, dep/month, bonus appetite
        ("AFF01", "Alpha Media", "hybrid", 120, 0.25, 0.40, 0.48, 0.20, 3.0, 0.08),
        ("AFF02", "Bravo Partners", "rev_share", 0, 0.35, 0.35, 0.44, 0.22, 2.9, 0.09),
        ("AFF03", "Charlie Network", "hybrid", 200, 0.40, 0.25, 0.55, 0.55, 1.6, 0.45),
    ],
    columns=[
        "affiliate_id", "affiliate_name", "deal_type", "cpa_usd", "rev_share_pct",
        "traffic_share", "ftd_rate", "churn", "dep_per_month", "bonus_appetite",
    ],
)

NETWORKS = pd.DataFrame(
    [
        # network, asset, share of deposits, network fee USD, PSP fee pct, required confirmations
        ("TRC20", "USDT", 0.46, 1.10, 0.0040, 19),
        ("ERC20", "USDT", 0.20, 6.50, 0.0040, 12),
        ("ERC20", "USDC", 0.10, 6.50, 0.0040, 12),
        ("POLYGON", "USDC", 0.08, 0.05, 0.0040, 128),
        ("BITCOIN", "BTC", 0.16, 3.20, 0.0090, 3),
    ],
    columns=["network", "asset", "share", "network_fee_usd", "psp_fee_pct", "required_confirmations"],
)

PROVIDERS = pd.DataFrame(
    [
        # provider, game_type, fee as share of GGR, base house edge
        ("SpinForge", "slots", 0.10, 0.040),
        ("ReelWorks", "slots", 0.12, 0.042),
        ("LiveDeal Studios", "live_casino", 0.15, 0.022),
    ],
    columns=["provider", "game_type", "fee_pct_of_ggr", "house_edge"],
)

# Monthly registrations ramp up as the casino grows.
BASE_REGS = np.linspace(600, 1500, len(MONTHS)).round().astype(int)

# Marketing CPM-style cost: spend needed per registration, by channel.
COST_PER_REG = {"paid_social": 95, "influencer": 80, "seo_organic": 28}


def tx_hash(seed: str, network: str) -> str:
    h = hashlib.sha256(seed.encode()).hexdigest()
    return ("0x" + h) if network in ("ERC20", "POLYGON") else h


def wallet(seed: str, network: str) -> str:
    h = hashlib.md5(seed.encode()).hexdigest()
    if network == "BITCOIN":
        return "bc1q" + h[:34]
    if network == "TRC20":
        return "T" + h[:33]
    return "0x" + h[:40]


def simulate(seed: int, brazil_pause: bool):
    """Simulate one version of the year. brazil_pause=False gives the plan view."""
    rng = np.random.default_rng(seed)
    players, deposits, withdrawals, activity, bonuses = [], [], [], [], []
    spend_rows = []
    pid = 0

    country_names = list(COUNTRIES)
    country_p = np.array([COUNTRIES[c][0] for c in country_names])
    chan_names = list(CHANNELS)
    chan_p = np.array([CHANNELS[c][0] for c in chan_names])
    net_p = NETWORKS["share"].to_numpy()

    for mi, month in enumerate(MONTHS):
        n_regs = rng.poisson(BASE_REGS[mi])
        countries = rng.choice(country_names, size=n_regs, p=country_p)
        channels = rng.choice(chan_names, size=n_regs, p=chan_p)

        # Q3 pause of Brazil paid social / influencer campaign.
        if brazil_pause and month.month in (8, 9, 10):
            drop = (countries == "BR") & np.isin(channels, ["paid_social", "influencer"])
            keep = ~drop | (rng.random(n_regs) < 0.15)
            countries, channels = countries[keep], channels[keep]

        # Marketing spend: proportional to registrations by channel and country.
        reg_df = pd.DataFrame({"country": countries, "channel": channels})
        for (c, ch), n in reg_df.groupby(["country", "channel"]).size().items():
            if ch == "affiliate":
                continue
            spend = n * COST_PER_REG[ch] * rng.normal(1.0, 0.05)
            spend_rows.append((str(month), ch, c, round(spend, 2)))

        for country, channel in zip(countries, channels):
            pid += 1
            player_id = f"P{pid:06d}"
            reg_day = rng.integers(1, month.days_in_month + 1)
            reg_ts = pd.Timestamp(year=month.year, month=month.month, day=reg_day) + pd.Timedelta(
                minutes=int(rng.integers(0, 1440))
            )

            aff_id = None
            if channel == "affiliate":
                aff = AFFILIATES.sample(1, weights="traffic_share", random_state=rng.integers(1e9)).iloc[0]
                aff_id = aff.affiliate_id
                ftd_rate, churn, dpm, bonus_app = aff.ftd_rate, aff.churn, aff.dep_per_month, aff.bonus_appetite
            else:
                _, ftd_rate, churn, dpm, bonus_app = CHANNELS[channel]

            # Players who mostly play live casino stay longer.
            prefers_live = rng.random() < (0.30 if country in ("CA", "DE", "JP") else 0.20)
            if prefers_live:
                churn *= 0.75

            players.append((player_id, reg_ts, country, channel, aff_id, "live_casino" if prefers_live else "slots"))

            if rng.random() > ftd_rate:
                continue  # registered, never deposited

            avg_dep, sigma = COUNTRIES[country][1], COUNTRIES[country][2]
            mu = np.log(avg_dep) - sigma**2 / 2
            active_month = mi
            first = True
            while active_month < len(MONTHS):
                m = MONTHS[active_month]
                n_dep = max(1, rng.poisson(dpm)) if first else rng.poisson(dpm)
                month_deposit_total = 0.0
                for d in range(n_dep):
                    if first and d == 0:
                        ts = reg_ts + pd.Timedelta(minutes=int(rng.integers(5, 2880)))
                    else:
                        start = pd.Timestamp(m.start_time) if not (first and active_month == mi) else reg_ts
                        span = (pd.Timestamp(m.end_time) - start).total_seconds()
                        ts = start + pd.Timedelta(seconds=float(rng.random() * max(span, 3600)))
                    if ts > pd.Timestamp("2025-12-31 23:59:59"):
                        continue
                    amt = float(np.clip(rng.lognormal(mu, sigma), 10, 25000))
                    ni = rng.choice(len(NETWORKS), p=net_p)
                    net = NETWORKS.iloc[ni]
                    fee = net.network_fee_usd + amt * net.psp_fee_pct
                    did = f"D{len(deposits) + 1:07d}"
                    deposits.append(
                        (did, player_id, ts, net.asset, net.network, "CoinPay" if net.network != "BITCOIN" else "BitBridge",
                         round(amt, 2), round(fee, 2), tx_hash(did + str(seed), net.network), wallet(player_id, net.network))
                    )
                    month_deposit_total += amt
                first = False

                if month_deposit_total > 0:
                    # Turnover: each deposited dollar is bet several times.
                    turnover = month_deposit_total * rng.uniform(7, 13)
                    live_share = rng.uniform(0.55, 0.85) if prefers_live else rng.uniform(0.0, 0.2)
                    for _, prov in PROVIDERS.iterrows():
                        if prov.game_type == "live_casino":
                            t = turnover * live_share
                        else:
                            t = turnover * (1 - live_share) * (0.6 if prov.provider == "SpinForge" else 0.4)
                        if t < 1:
                            continue
                        edge = prov.house_edge + rng.normal(0, 0.012)
                        activity.append((player_id, str(m), prov.provider, prov.game_type, round(t, 2), round(t * (1 - edge), 2)))

                    # Bonuses: deposit match / free spins / cashback.
                    if rng.random() < 0.35 + bonus_app:
                        btype = rng.choice(["deposit_match", "free_spins", "cashback"], p=[0.5, 0.3, 0.2])
                        pct = {"deposit_match": 0.30, "free_spins": 0.10, "cashback": 0.08}[btype]
                        amount = month_deposit_total * pct * (1 + 2.5 * bonus_app) * rng.uniform(0.7, 1.3)
                        wager_x = {"deposit_match": 35, "free_spins": 40, "cashback": 1}[btype]
                        # Bonus hunters clear wagering more often and walk away with the money.
                        released = rng.random() < (0.35 + bonus_app)
                        bts = pd.Timestamp(m.start_time) + pd.Timedelta(days=int(rng.integers(0, m.days_in_month)))
                        if bts >= reg_ts:
                            bonuses.append((f"B{len(bonuses) + 1:07d}", player_id, bts, btype, round(amount, 2), wager_x,
                                            round(amount if released else amount * rng.uniform(0.0, 0.3), 2)))

                    # Withdrawals: part of the balance leaves the platform.
                    if rng.random() < 0.55:
                        w_amt = month_deposit_total * rng.uniform(0.3, 0.9)
                        ni = rng.choice(len(NETWORKS), p=net_p)
                        net = NETWORKS.iloc[ni]
                        wts = pd.Timestamp(m.start_time) + pd.Timedelta(days=int(rng.integers(0, m.days_in_month)))
                        if wts >= reg_ts:
                            withdrawals.append((f"W{len(withdrawals) + 1:07d}", player_id, wts, net.asset, net.network,
                                                round(w_amt, 2), round(net.network_fee_usd, 2)))

                if rng.random() < churn:
                    break
                active_month += 1

    return (
        pd.DataFrame(players, columns=["player_id", "registered_at", "country", "channel", "affiliate_id", "preferred_game"]),
        pd.DataFrame(deposits, columns=["deposit_id", "player_id", "created_at", "asset", "network", "psp",
                                        "amount_usd", "fee_usd", "tx_hash", "from_wallet"]),
        pd.DataFrame(withdrawals, columns=["withdrawal_id", "player_id", "created_at", "asset", "network",
                                           "amount_usd", "network_fee_usd"]),
        pd.DataFrame(activity, columns=["player_id", "month", "provider", "game_type", "turnover_usd", "payout_usd"]),
        pd.DataFrame(bonuses, columns=["bonus_id", "player_id", "granted_at", "bonus_type", "bonus_amount_usd",
                                       "wagering_requirement_x", "released_usd"]),
        pd.DataFrame(spend_rows, columns=["month", "channel", "country", "spend_usd"]),
    )


def build_onchain(deposits: pd.DataFrame, seed: int) -> pd.DataFrame:
    """Blockchain view of incoming transfers, with realistic reconciliation breaks."""
    rng = np.random.default_rng(seed)
    req = dict(zip(NETWORKS.network, NETWORKS.required_confirmations))
    hot_wallet = {"TRC20": "TCasinoHotWallet0000000000000000001", "ERC20": "0xCas1n0H0tWa11et00000000000000000000001",
                  "POLYGON": "0xCas1n0H0tWa11et00000000000000000000001", "BITCOIN": "bc1qcasinohotwallet000000000000000001"}
    rows = []
    for d in deposits.itertuples(index=False):
        r = rng.random()
        if r < 0.003:
            continue  # credited on platform, never arrived on-chain
        amount = d.amount_usd
        if r < 0.008:
            amount = round(amount * rng.uniform(0.80, 0.97), 2)  # amount mismatch (partial / fee-on-transfer)
        conf = int(req[d.network] + rng.integers(0, 2000))
        if 0.008 <= r < 0.012:
            conf = int(rng.integers(0, req[d.network]))  # credited before enough confirmations
        rows.append((d.tx_hash, d.network, d.asset, d.from_wallet, hot_wallet[d.network], amount,
                     d.created_at - pd.Timedelta(seconds=int(rng.integers(20, 900))), conf))
    # Transfers that reached the hot wallet but were never credited to a player.
    for i in range(int(len(deposits) * 0.003)):
        d = deposits.iloc[rng.integers(len(deposits))]
        rows.append((tx_hash(f"orphan{i}{seed}", d.network), d.network, d.asset, wallet(f"orphan{i}", d.network),
                     hot_wallet[d.network], round(float(rng.lognormal(4.5, 0.8)), 2), d.created_at,
                     int(req[d.network] + rng.integers(0, 2000))))
    return pd.DataFrame(rows, columns=["tx_hash", "network", "asset", "from_wallet", "to_wallet",
                                       "amount_usd", "block_time", "confirmations"])


def build_budget(plan_players, plan_deposits, plan_activity, plan_bonus, plan_spend) -> pd.DataFrame:
    """Budget = the plan-run outcome by country and month, plus a 3% stretch target."""
    pc = plan_players.set_index("player_id")["country"]
    dep = plan_deposits.assign(month=plan_deposits.created_at.dt.to_period("M").astype(str), country=plan_deposits.player_id.map(pc))
    act = plan_activity.assign(country=plan_activity.player_id.map(pc))
    bon = plan_bonus.assign(month=plan_bonus.granted_at.dt.to_period("M").astype(str), country=plan_bonus.player_id.map(pc))
    ftd = dep.sort_values("created_at").drop_duplicates("player_id")

    g = pd.DataFrame(index=pd.MultiIndex.from_product([[str(m) for m in MONTHS], list(COUNTRIES)], names=["month", "country"]))
    g["deposits_usd"] = dep.groupby(["month", "country"]).amount_usd.sum()
    g["active_depositors"] = dep.groupby(["month", "country"]).player_id.nunique()
    g["ggr_usd"] = act.assign(ggr=act.turnover_usd - act.payout_usd).groupby(["month", "country"]).ggr.sum()
    g["bonus_cost_usd"] = bon.groupby(["month", "country"]).released_usd.sum()
    g["ngr_usd"] = g.ggr_usd - g.bonus_cost_usd
    g["ftd_count"] = ftd.groupby(["month", "country"]).size()
    g["marketing_spend_usd"] = plan_spend.groupby(["month", "country"]).spend_usd.sum()
    g = (g.fillna(0) * 1.03).round(0)
    out = g.reset_index().melt(id_vars=["month", "country"], var_name="metric", value_name="plan_value")
    return out.sort_values(["month", "country", "metric"])


def main():
    OUT.mkdir(exist_ok=True)
    players, deposits, withdrawals, activity, bonuses, spend = simulate(seed=42, brazil_pause=True)
    plan = simulate(seed=7, brazil_pause=False)
    onchain = build_onchain(deposits, seed=11)
    budget = build_budget(plan[0], plan[1], plan[3], plan[4], plan[5])

    tables = {
        "players": players,
        "affiliates": AFFILIATES[["affiliate_id", "affiliate_name", "deal_type", "cpa_usd", "rev_share_pct"]],
        "deposits": deposits,
        "withdrawals": withdrawals,
        "game_activity": activity,
        "game_providers": PROVIDERS[["provider", "game_type", "fee_pct_of_ggr"]],
        "bonuses": bonuses,
        "marketing_spend": spend,
        "networks": NETWORKS[["network", "asset", "network_fee_usd", "psp_fee_pct", "required_confirmations"]],
        "onchain_transactions": onchain,
        "budget": budget,
    }
    for name, df in tables.items():
        df.to_csv(OUT / f"{name}.csv", index=False)
        print(f"{name:22s} {len(df):>8,d} rows")


if __name__ == "__main__":
    main()
