from typing import Any

FINISHING = {
    "اقتصادي": 0.80,
    "متوسط": 1.00,
    "سوبر لوكس": 1.35,
    "ألترا لوكس": 1.70,
}

def estimate(payload: dict[str, Any], pricing: dict[str, Any]) -> dict[str, Any]:
    area = float(payload["floor_area"])
    floors = int(payload["floors"])
    total_area = area * floors
    finish = payload.get("finishing_level", "متوسط")
    if finish not in FINISHING:
        raise ValueError("مستوى التشطيب غير معروف")

    c = pricing["coefficients"]
    p = pricing["unit_prices"]
    quantities = {
        "concrete_m3": total_area * c["concrete_m3_per_m2"],
        "steel_kg": total_area * c["steel_kg_per_m2"],
        "cement_bag": total_area * c["cement_bag_per_m2"],
        "sand_m3": total_area * c["sand_m3_per_m2"],
        "aggregate_m3": total_area * c["aggregate_m3_per_m2"],
    }
    costs = {
        "concrete": quantities["concrete_m3"] * p["concrete"],
        "steel": quantities["steel_kg"] * p["steel"],
        "cement": quantities["cement_bag"] * p["cement"],
        "sand": quantities["sand_m3"] * p["sand"],
        "aggregate": quantities["aggregate_m3"] * p["aggregate"],
        "labor": total_area * c["labor_cost_per_m2"] if c["labor_cost_per_m2"] else total_area * p["labor"],
        "finishing": total_area * p["finishing_per_m2"] * FINISHING[finish],
        "facade": total_area * p["facade_per_m2"],
    }
    direct = sum(costs.values())
    admin_rate = max(0, min(float(payload.get("admin_percent", 5)), 100)) / 100
    contingency_rate = max(0, min(float(payload.get("contingency_percent", 7)), 100)) / 100
    admin = direct * admin_rate
    contingency = (direct + admin) * contingency_rate
    total = direct + admin + contingency
    return {
        "currency": "EGP", "floor_area": area, "floors": floors,
        "total_built_area": total_area, "finishing_level": finish,
        "quantities": quantities, "cost_breakdown": costs,
        "direct_cost": direct, "admin_cost": admin,
        "contingency_cost": contingency, "estimated_total": total,
        "prices_configured": any(float(v) > 0 for v in p.values()),
        "disclaimer": "تقدير مبدئي بمعاملات افتراضية؛ لا يُعد حصرًا تنفيذيًا أو مقايسة معتمدة."
    }
