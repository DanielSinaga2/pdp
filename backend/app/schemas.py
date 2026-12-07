from typing import Annotated, Literal
from uuid import UUID

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field

Label = Literal["bacterial_leaf_blight", "blast", "brown_spot", "tungro", "healthy"]
Probability = Annotated[float, Field(ge=0, le=1, allow_inf_nan=False)]
Certainty = Annotated[float, Field(ge=-1, le=1, allow_inf_nan=False)]
Severity = Annotated[float, Field(ge=0, le=100, allow_inf_nan=False)]
Factor = Annotated[float, Field(ge=0, le=10, allow_inf_nan=False)]

class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")

class ExpertAnalysis(StrictModel):
    severity_percent: Severity | None = None
    hst: Annotated[float, Field(ge=0, le=150, allow_inf_nan=False)] | None = None
    humidity_percent: Severity | None = None
    temperature_c: Annotated[float, Field(ge=-30, le=70, allow_inf_nan=False)] | None = None
    rainfall_7d_mm: Annotated[float, Field(ge=0, le=2000, allow_inf_nan=False)] | None = None
    cf_score: Certainty | None = None
    cf_candidate: Label | None = None
    diagnosis_certain: bool | None = None
    urea_factor: Factor | None = None
    kcl_factor: Factor | None = None
    chemical_score: Probability | None = None
    recommendations: Annotated[list[Annotated[str, Field(max_length=2000)]], Field(max_length=20)] = Field(default_factory=list)

class HistoryWrite(StrictModel):
    label_code: Label
    confidence: Probability
    scanned_at: AwareDatetime
    is_simulated: bool = False
    analysis: ExpertAnalysis | None = None

class HistoryRead(HistoryWrite):
    id: UUID

class HistoryPage(StrictModel):
    items: list[HistoryRead]
    limit: int
    offset: int
