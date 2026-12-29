"""Builds the deployable page (index.html) from backend/app/pricing.json.

The page embeds the pricedata so it also works with no API, and calls the API
when it is reachable. One source of truth for prices: backend/app/pricing.json.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
pricing = json.loads((ROOT / "backend/app/pricing.json").read_text(encoding="utf-8"))
template = (ROOT / "web/index.template.html").read_text(encoding="utf-8")
payload = json.dumps(pricing, ensure_ascii=False, indent=1).replace("</", "<\\/")
html = template.replace("__PRICING_JSON__", payload)
(ROOT / "index.html").write_text(html, encoding="utf-8")
(ROOT / "web/index.html").write_text(html, encoding="utf-8")
print("built index.html", len(html), "bytes")
