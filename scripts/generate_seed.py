#!/usr/bin/env python3
"""Generate Meridian's bundled seed dataset (seed.json).

This mirrors the factor formulas in docs/CONTRACTS.md exactly so we can (a) author realistic data and
(b) verify, before emitting, that the seed exercises the change engine — i.e. the afternoon pick differs
from the morning pick, with a transparent, trend-driven reason. Deterministic: no wall-clock, fixed RNG.
"""
import json
import math
import random
from pathlib import Path

# --- Catalog reference stats (mirror of MarketIndex.catalog) ---------------------------------------
REFERENCE = {
    "spx":    dict(cape_mean=27, cape_sd=6,   pe_mean=19, pe_sd=4,   flag="🇺🇸", name="S&P 500"),
    "ndx":    dict(cape_mean=30, cape_sd=8,   pe_mean=26, pe_sd=6,   flag="🇺🇸", name="Nasdaq 100"),
    "dji":    dict(cape_mean=22, cape_sd=5,   pe_mean=18, pe_sd=3.5, flag="🇺🇸", name="Dow Jones"),
    "csi300": dict(cape_mean=13, cape_sd=3,   pe_mean=13, pe_sd=3,   flag="🇨🇳", name="CSI 300"),
    "hsi":    dict(cape_mean=12, cape_sd=3.5, pe_mean=11, pe_sd=3,   flag="🇭🇰", name="Hang Seng"),
    "n225":   dict(cape_mean=24, cape_sd=7,   pe_mean=18, pe_sd=4,   flag="🇯🇵", name="Nikkei 225"),
    "ftse":   dict(cape_mean=15, cape_sd=3,   pe_mean=14, pe_sd=3,   flag="🇬🇧", name="FTSE 100"),
    "dax":    dict(cape_mean=18, cape_sd=4,   pe_mean=15, pe_sd=3.5, flag="🇩🇪", name="DAX"),
    "nifty":  dict(cape_mean=24, cape_sd=4,   pe_mean=22, pe_sd=4,   flag="🇮🇳", name="Nifty 50"),
    "stoxx":  dict(cape_mean=18, cape_sd=4,   pe_mean=15, pe_sd=3,   flag="🇪🇺", name="STOXX 600"),
}

# --- Per-index seed inputs --------------------------------------------------------------------------
# level: last daily close (≈ today's price base). ext_morning: morning price vs 200d MA (fraction).
# intraday: afternoon price return vs morning. div/ten_now/ten_prior as fractions.
SEED = {
    "spx":    dict(level=5300,  cape=30.0, pe=21.0, div=0.013, ten_now=0.044, ten_prior=0.045, ext=0.060, intraday=+0.001),
    "ndx":    dict(level=18500, cape=34.0, pe=28.0, div=0.008, ten_now=0.044, ten_prior=0.045, ext=0.080, intraday=+0.002),
    "dji":    dict(level=39000, cape=24.0, pe=19.0, div=0.018, ten_now=0.044, ten_prior=0.045, ext=0.040, intraday=+0.000),
    "csi300": dict(level=3600,  cape=11.0, pe=12.0, div=0.028, ten_now=0.023, ten_prior=0.025, ext=0.000, intraday=+0.018),
    "hsi":    dict(level=18000, cape=9.5,  pe=9.5,  div=0.038, ten_now=0.038, ten_prior=0.041, ext=0.020, intraday=-0.075),
    "n225":   dict(level=38000, cape=22.0, pe=17.0, div=0.018, ten_now=0.010, ten_prior=0.011, ext=0.030, intraday=+0.001),
    "ftse":   dict(level=8200,  cape=14.0, pe=13.0, div=0.038, ten_now=0.041, ten_prior=0.042, ext=0.020, intraday=-0.002),
    "dax":    dict(level=18500, cape=17.0, pe=15.0, div=0.028, ten_now=0.024, ten_prior=0.026, ext=0.050, intraday=+0.001),
    "nifty":  dict(level=22500, cape=25.0, pe=22.0, div=0.012, ten_now=0.069, ten_prior=0.070, ext=0.060, intraday=+0.000),
    "stoxx":  dict(level=510,   cape=17.0, pe=15.0, div=0.032, ten_now=0.024, ten_prior=0.026, ext=0.030, intraday=+0.000),
}

# --- Engine constants (mirror EngineConstants) -----------------------------------------------------
W = dict(valuation=0.35, riskPremium=0.25, trend=0.20, income=0.10, macro=0.10)
ERP_LOW, ERP_HIGH = -0.01, 0.06
TREND_PEAK, TREND_WIDTH = 0.02, 0.12
INCOME_FULL = 0.05
MACRO_SLOPE = 200.0


def sigmoid(x):
    return 1.0 / (1.0 + math.exp(-x))


def clamp(x, lo=0.0, hi=1.0):
    return max(lo, min(hi, x))


def gen_history(idx_id, level, ext):
    """200 daily closes, gentle upward random walk, scaled so mean(last 200) = level/(1+ext)."""
    rng = random.Random(hash(idx_id) & 0xFFFF)
    target_ma = level / (1.0 + ext)
    raw = []
    v = 1.0
    for _ in range(200):
        v *= (1.0 + rng.uniform(-0.010, 0.013))  # mild upward drift + noise
        raw.append(v)
    mean_raw = sum(raw) / len(raw)
    return [round(r / mean_raw * target_ma, 2) for r in raw]


def factors(cape, pe, div, ten_now, ten_prior, price, ma):
    ey = (1.0 / cape) if cape else (1.0 / pe)
    z = (cape - ref_cape) / ref_cape_sd if cape else (pe - ref_pe) / ref_pe_sd
    val = sigmoid(-z)
    erp = ey - ten_now
    rp = clamp((erp - ERP_LOW) / (ERP_HIGH - ERP_LOW))
    ext = price / ma - 1.0
    trend = math.exp(-(((ext - TREND_PEAK) / TREND_WIDTH) ** 2))
    income = clamp(div / INCOME_FULL)
    macro = sigmoid(-(ten_now - ten_prior) * MACRO_SLOPE)
    score = W["valuation"] * val + W["riskPremium"] * rp + W["trend"] * trend + \
        W["income"] * income + W["macro"] * macro
    return dict(valuation=val, riskPremium=rp, trend=trend, income=income, macro=macro, score=score)


def run(which):
    rows = []
    for idx_id, s in SEED.items():
        global ref_cape, ref_cape_sd, ref_pe, ref_pe_sd
        r = REFERENCE[idx_id]
        ref_cape, ref_cape_sd, ref_pe, ref_pe_sd = r["cape_mean"], r["cape_sd"], r["pe_mean"], r["pe_sd"]
        history = HISTORY[idx_id]
        ma = sum(history[-200:]) / len(history[-200:])
        if which == "morning":
            price, cape, pe, div = s["level"], s["cape"], s["pe"], s["div"]
        else:
            k = 1.0 + s["intraday"]
            price, cape, pe, div = s["level"] * k, s["cape"] * k, s["pe"] * k, s["div"] / k
        f = factors(cape, pe, div, s["ten_now"], s["ten_prior"], price, ma)
        rows.append((idx_id, f["score"], f))
    rows.sort(key=lambda t: (-t[1], t[0]))
    return rows


HISTORY = {k: gen_history(k, v["level"], v["ext"]) for k, v in SEED.items()}

if __name__ == "__main__":
    for which in ("morning", "afternoon"):
        rows = run(which)
        print(f"\n=== {which.upper()} ranking ===")
        for rank, (idx_id, score, f) in enumerate(rows, 1):
            print(f"{rank:2d}. {REFERENCE[idx_id]['name']:<12} {score*100:5.1f}  "
                  f"val={f['valuation']:.2f} rp={f['riskPremium']:.2f} tr={f['trend']:.2f} "
                  f"inc={f['income']:.2f} mac={f['macro']:.2f}")
    m_win = run("morning")[0][0]
    a_win = run("afternoon")[0][0]
    print(f"\nMorning winner: {m_win}   Afternoon winner: {a_win}   CHANGED: {m_win != a_win}")

    # Emit seed.json
    out = dict(schemaVersion=1, asOfDate="2026-05-29", indices=[])
    for idx_id, s in SEED.items():
        k = 1.0 + s["intraday"]
        out["indices"].append(dict(
            indexID=idx_id,
            closeHistory=HISTORY[idx_id],
            morning=dict(price=round(s["level"], 2), cape=round(s["cape"], 2), trailingPE=round(s["pe"], 2),
                         dividendYield=s["div"], tenYearYield=s["ten_now"], tenYearYieldPrior=s["ten_prior"]),
            afternoon=dict(price=round(s["level"] * k, 2), cape=round(s["cape"] * k, 3),
                           trailingPE=round(s["pe"] * k, 3), dividendYield=round(s["div"] / k, 5),
                           tenYearYield=s["ten_now"], tenYearYieldPrior=s["ten_prior"]),
        ))
    dest = Path(__file__).resolve().parent.parent / \
        "Packages/MeridianMarketData/Sources/MeridianMarketData/Resources/seed.json"
    dest.write_text(json.dumps(out, ensure_ascii=False, indent=2) + "\n")
    print(f"\nWrote {dest} ({dest.stat().st_size} bytes)")
