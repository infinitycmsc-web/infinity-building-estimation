import json
from pathlib import Path
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel, Field
from .estimator import estimate

app = FastAPI(title="INFINITY Building Estimation API", version="0.2.0")
PRICING_PATH = Path(__file__).with_name("pricing.json")

class EstimateRequest(BaseModel):
    floor_area: float = Field(gt=0, le=100000)
    floors: int = Field(gt=0, le=200)
    building_type: str = "سكني"
    finishing_level: str = "متوسط"
    governorate: str = "القاهرة"
    admin_percent: float = Field(default=5, ge=0, le=100)
    contingency_percent: float = Field(default=7, ge=0, le=100)

def load_pricing():
    return json.loads(PRICING_PATH.read_text(encoding="utf-8"))

@app.get("/health")
def health():
    return {"status": "ok", "version": "0.2.0"}

@app.get("/api/prices")
def prices():
    return load_pricing()

@app.post("/api/estimate")
def create_estimate(request: EstimateRequest):
    try:
        return estimate(request.model_dump(), load_pricing())
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc))
