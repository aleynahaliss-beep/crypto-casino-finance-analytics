# Memo: FY2025 performance and five decisions

**To:** Group CFO · **From:** Financial Analyst · **Data:** Jan–Dec 2025 (synthetic)

## Bottom line

The casino is operationally healthy but buys too many of its players at a loss.
Of $1.65M GGR, $1.04M survives bonus, provider and payment costs (74% of NGR).
Acquisition then takes $957k, leaving **$87k** of profit. Two sources alone lost
**$244k**. Fixing them, plus cheaper payment routing, could add roughly
**$300k a year** at today's volume.

## Decisions requested

**1. Terminate or renegotiate Charlie Network.** *Impact: +$149k a year.*
781 FTDs at $200 CPA brought a 6-month LTV of $4 per player. Bonus cost is 49%
of the GGR they generate (10–14% for every other source), and 22% of them are
flagged as bonus hunters (2–4% elsewhere). If we keep the partner: no CPA, rev
share with negative carry-over, and no deposit-match bonus for their traffic.

**2. Cut paid social, or cap its CAC near $150.** *Impact: up to +$95k a year.*
CAC is $251 against a 6-month LTV of $194 (0.77x), and the Jan–Jun cohorts have
not paid back within the year. SEO (CAC $58, 5.4x) and Alpha Media (CAC $120,
1.5x, payback in 3 months) can absorb part of the budget. Influencer is
break-even (-$7k, 1.1x): keep, but review in Q2.

**3. Route stablecoin deposits to TRC20 and Polygon by default.** *Impact: up to $74k a year.*
ERC20 carries 30% of deposit volume but 60% of deposit fees: 6.6% of every
dollar, against 1.4% on TRC20 and 0.5% on Polygon. Setting TRC20/Polygon as the
default and a $500 minimum on ERC20 captures most of the saving. This is an
upper bound; it assumes all small ERC20 depositors switch.

**4. Close the reconciliation gaps.** *Exposure: $70k across 652 transactions.*
98.5% of deposits match the blockchain. Of the rest:

| Break | Transactions | Value | Action |
|---|---:|---:|---|
| Credited, no funds on-chain | 143 | $14.2k | Freeze balances, investigate bug or fraud |
| Funds on-chain, never credited | 131 | $15.6k | Credit players before complaints arrive |
| Credited before required confirmations | 175 | $16.9k | Enforce the confirmation rule before crediting |
| Amount differs from on-chain | 203 | $23.6k (net over-credit $2.5k) | Correct balances to the on-chain amount |

**5. Reforecast 2026 from the variance drivers.**
Deposits ended 8.1% below budget ($4.65M vs $5.06M) and NGR 9.2% below.

| Market | Variance | Driver |
|---|---:|---|
| Brazil | -$148k (-13%) | Volume: FTDs 22% below plan in Q3–Q4 after the campaign paused Aug–Oct |
| Germany | -$133k (-18%) | Volume: fewer depositors than plan in every quarter; needs an explanation from the country team |
| Turkey | -$63k (-6%) | Mostly value: depositors deposit less than planned (-$40k of the gap) |

Restart Brazil with the CAC cap in decision 2, and do not carry Germany's plan
into 2026 until the depositor gap is explained.

## Method

Seven SQL analyses on one shared player-by-month P&L view, so every number ties
to the same definitions. Queries, definitions and limits: see the
[README](README.md).
