"""
Draw the two README charts from the analysis outputs.

Run after run_analysis.py:
    python scripts/make_charts.py
"""

from pathlib import Path

import matplotlib
import pandas as pd

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "output"

TEXT, TEXT_2, GRID = "#191919", "#666666", "#e6e6e6"
TOTAL, COST = "#257de0", "#b8b8b8"
GAIN, LOSS = "#257de0", "#f47230"

plt.rcParams.update({
    "font.family": "DejaVu Sans", "font.size": 10, "text.color": TEXT, "text.parse_math": False,
    "axes.edgecolor": GRID, "axes.labelcolor": TEXT_2, "xtick.color": TEXT_2, "ytick.color": TEXT_2,
})


def usd_k(v):
    sign = "-" if v < 0 else ""
    v = abs(v)
    return f"{sign}${v / 1000:,.0f}k" if v >= 1000 else f"{sign}${v:,.0f}"


def pnl_bridge():
    p = pd.read_csv(OUT / "01_monthly_pnl.csv").drop(columns="month").sum()
    steps = [
        ("GGR", p.ggr_usd, "total"),
        ("Bonus cost", -p.bonus_cost_usd, "cost"),
        ("Provider fees", -p.provider_fees_usd, "cost"),
        ("Payment fees", -p.payment_fees_usd, "cost"),
        ("Marketing spend", -p.marketing_spend_usd, "cost"),
        ("Affiliate CPA", -p.affiliate_cpa_usd, "cost"),
        ("Affiliate rev share", -p.affiliate_rev_share_usd, "cost"),
        ("Profit after\nacquisition", p.contribution_after_acquisition_usd, "total"),
    ]
    fig, ax = plt.subplots(figsize=(10, 4.6), dpi=150)
    running = 0
    for i, (label, value, kind) in enumerate(steps):
        if kind == "total":
            bottom, height, color = 0, value, TOTAL
            running = value
        else:
            bottom, height, color = running + value, -value, COST
            running += value
        ax.bar(i, height, bottom=bottom, width=0.62, color=color, edgecolor="white", linewidth=2)
        ax.text(i, bottom + height + 18000, usd_k(value), ha="center", va="bottom", fontsize=9,
                color=TEXT if kind == "total" else TEXT_2)
    ax.set_xticks(range(len(steps)), [s[0] for s in steps], fontsize=9)
    ax.yaxis.set_major_formatter(lambda v, _: usd_k(v))
    ax.grid(axis="y", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    for s in ("top", "right", "left"):
        ax.spines[s].set_visible(False)
    ax.tick_params(length=0)
    ax.set_title("FY2025: $1.65M of GGR leaves $87k of profit after acquisition cost",
                 loc="left", fontsize=12, fontweight="bold", pad=14)
    fig.tight_layout()
    fig.savefig(OUT / "chart_pnl_bridge.png")
    plt.close(fig)


def source_profit():
    s = pd.read_csv(OUT / "03_channel_cac_payback.csv").sort_values("profit_after_acquisition_usd")
    labels = s.source.str.replace("_", " ").str.replace("seo organic", "SEO / organic").str.replace("paid social", "Paid social").str.replace("influencer", "Influencer")
    fig, ax = plt.subplots(figsize=(10, 3.8), dpi=150)
    colors = [GAIN if v >= 0 else LOSS for v in s.profit_after_acquisition_usd]
    ax.barh(labels, s.profit_after_acquisition_usd, color=colors, height=0.6, edgecolor="white", linewidth=2)
    for y, v in enumerate(s.profit_after_acquisition_usd):
        ax.text(v + (4000 if v >= 0 else -4000), y, usd_k(v), va="center", ha="left" if v >= 0 else "right", fontsize=9)
    ax.axvline(0, color=TEXT_2, linewidth=1)
    ax.xaxis.set_major_formatter(lambda v, _: usd_k(v))
    ax.set_xlim(s.profit_after_acquisition_usd.min() - 45000, s.profit_after_acquisition_usd.max() + 45000)
    ax.grid(axis="x", color=GRID, linewidth=0.8)
    ax.set_axisbelow(True)
    for sp in ("top", "right", "left", "bottom"):
        ax.spines[sp].set_visible(False)
    ax.tick_params(length=0)
    ax.set_title("Profit after acquisition cost by source, FY2025: three sources lose money",
                 loc="left", fontsize=12, fontweight="bold", pad=14)
    fig.tight_layout()
    fig.savefig(OUT / "chart_profit_by_source.png")
    plt.close(fig)


if __name__ == "__main__":
    pnl_bridge()
    source_profit()
    print("Charts written to output/")
