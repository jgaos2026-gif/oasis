from __future__ import annotations

from dataclasses import dataclass
from enum import Enum
from typing import Any

from .connector_broker import ConnectorDenied, SovereignConnectorBroker
from .consequence_geometry import DecisionInput, DecisionResult, GeometryOfConsequenceEngine


class Brick1Error(RuntimeError):
    pass


class Brick1ExceptionState(str, Enum):
    NORMAL = "NORMAL"
    RETRYABLE_EXCEPTION = "RETRYABLE_EXCEPTION"
    QUARANTINED = "QUARANTINED"
    WAITING_CUSTOMER = "WAITING_CUSTOMER"
    WAITING_PAYMENT = "WAITING_PAYMENT"
    WAITING_QA = "WAITING_QA"
    RECOVERY = "RECOVERY"
    OWNER_REVIEW = "OWNER_REVIEW"


AVA_ALLOWED_REQUESTS = {
    "SET_QUOTE",
    "START_PRODUCTION",
    "REQUEST_QA",
    "FULFILL",
    "ARCHIVE",
    "ESCALATE_EXCEPTION",
    "CONSEQUENCE_RECOMMENDATION",
}
AVA_ALLOWED_EXCEPTION_STATES = {
    Brick1ExceptionState.RETRYABLE_EXCEPTION,
    Brick1ExceptionState.WAITING_CUSTOMER,
    Brick1ExceptionState.WAITING_PAYMENT,
    Brick1ExceptionState.WAITING_QA,
}
HIGH_RISK_EXCEPTION_STATES = {
    Brick1ExceptionState.QUARANTINED,
    Brick1ExceptionState.RECOVERY,
    Brick1ExceptionState.OWNER_REVIEW,
}


@dataclass(frozen=True)
class Brick1Request:
    order_id: str
    action: str
    correlation_id: str
    payload: dict[str, Any]


class Brick1Clip:
    """Governed OASIS CLIP contract for Jays Graphic Arts Brick 1.

    AVA supervises normal operations and routine exceptions, but cannot approve,
    validate, certify, or directly promote trust. Raw customer payloads remain
    inside Brick 1; only hashes/references cross the Sovereign Stitch boundary.
    """

    def __init__(
        self,
        broker: SovereignConnectorBroker | None = None,
        consequence_engine: GeometryOfConsequenceEngine | None = None,
    ) -> None:
        self.broker = broker or SovereignConnectorBroker()
        self.consequence_engine = consequence_engine or GeometryOfConsequenceEngine()

    def submit_ava_request(self, request: Brick1Request) -> dict[str, Any]:
        if request.action not in AVA_ALLOWED_REQUESTS:
            raise Brick1Error("AVA action outside Brick 1 operating authority")
        capability = self.broker.issue_capability(
            connector_id="AVA_TO_STITCH",
            subject_id="ava:brick1-supervisor",
            source="AVA",
            destination="SOVEREIGN_STITCH",
            actions=["request.submit"],
            ttl_seconds=60,
            correlation_id=request.correlation_id,
        )
        return self.broker.authorize(
            capability,
            action="request.submit",
            payload={
                "brick": "JGA_BRICK_ONE_CLIP",
                "order_ref": request.order_id,
                "operation": request.action,
                "payload_ref_only": True,
            },
        )

    def analyze_consequence(
        self,
        *,
        order_id: str,
        correlation_id: str,
        decision: DecisionInput,
    ) -> tuple[DecisionResult, dict[str, Any]]:
        """Analyze a decision, then submit only a reference-safe recommendation.

        This does not execute or certify the recommendation. VERA/Qubex/Stitch
        remain the independent authorization path.
        """
        result = self.consequence_engine.evaluate(decision)
        reference = result.spine_reference()
        capability = self.broker.issue_capability(
            connector_id="AVA_TO_STITCH",
            subject_id="ava:brick1-supervisor",
            source="AVA",
            destination="SOVEREIGN_STITCH",
            actions=["request.submit"],
            ttl_seconds=60,
            correlation_id=correlation_id,
        )
        envelope = self.broker.authorize(
            capability,
            action="request.submit",
            payload={
                "brick": "JGA_BRICK_ONE_CLIP",
                "order_ref": order_id,
                "operation": "CONSEQUENCE_RECOMMENDATION",
                "decision_ref": reference,
                "payload_ref_only": True,
            },
        )
        return result, envelope

    def open_ava_exception(
        self,
        *,
        order_id: str,
        state: Brick1ExceptionState,
        correlation_id: str,
        code: str,
    ) -> dict[str, Any]:
        if state not in AVA_ALLOWED_EXCEPTION_STATES:
            raise Brick1Error("AVA cannot unilaterally open high-risk exception state")
        capability = self.broker.issue_capability(
            connector_id="AVA_TO_STITCH",
            subject_id="ava:brick1-supervisor",
            source="AVA",
            destination="SOVEREIGN_STITCH",
            actions=["request.submit"],
            ttl_seconds=60,
            correlation_id=correlation_id,
        )
        return self.broker.authorize(
            capability,
            action="request.submit",
            payload={
                "brick": "JGA_BRICK_ONE_CLIP",
                "order_ref": order_id,
                "operation": "OPEN_EXCEPTION",
                "exception_state": state.value,
                "code": code,
                "payload_ref_only": True,
            },
        )

    def request_high_risk_exception(
        self,
        *,
        order_id: str,
        state: Brick1ExceptionState,
        correlation_id: str,
        code: str,
    ) -> dict[str, Any]:
        if state not in HIGH_RISK_EXCEPTION_STATES:
            raise Brick1Error("state is not a high-risk exception")
        return self.submit_ava_request(
            Brick1Request(
                order_id=order_id,
                action="ESCALATE_EXCEPTION",
                correlation_id=correlation_id,
                payload={"requested_state": state.value, "code": code},
            )
        )

    def forbid_direct_certification(self) -> None:
        try:
            self.broker.issue_capability(
                connector_id="AVA_TO_STITCH",
                subject_id="ava:brick1-supervisor",
                source="AVA",
                destination="SOVEREIGN_STITCH",
                actions=["certify.self"],
            )
        except ConnectorDenied:
            return
        raise Brick1Error("connector broker unexpectedly allowed AVA self-certification")
