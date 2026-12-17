from __future__ import annotations

import hashlib
import json
import time
import uuid
from dataclasses import dataclass, field
from enum import Enum
from typing import Any, Iterable


class TrustState(str, Enum):
    INGRESS = "INGRESS"
    UNVERIFIED = "UNVERIFIED"
    QUARANTINED = "QUARANTINED"
    VERIFIED = "VERIFIED"
    VALIDATED = "VALIDATED"
    CERTIFIED = "CERTIFIED"
    ACTIVE = "ACTIVE"
    FAILED = "FAILED"
    RECOVERY = "RECOVERY"


class TrustError(RuntimeError):
    pass


ALLOWED_TRANSITIONS: dict[TrustState, set[TrustState]] = {
    TrustState.INGRESS: {TrustState.UNVERIFIED},
    TrustState.UNVERIFIED: {TrustState.VERIFIED, TrustState.QUARANTINED, TrustState.FAILED},
    TrustState.VERIFIED: {TrustState.VALIDATED, TrustState.QUARANTINED, TrustState.FAILED},
    TrustState.VALIDATED: {TrustState.CERTIFIED, TrustState.QUARANTINED, TrustState.FAILED},
    TrustState.CERTIFIED: {TrustState.ACTIVE, TrustState.QUARANTINED},
    TrustState.ACTIVE: {TrustState.QUARANTINED, TrustState.FAILED},
    TrustState.QUARANTINED: {TrustState.RECOVERY, TrustState.FAILED},
    TrustState.RECOVERY: {TrustState.UNVERIFIED, TrustState.FAILED},
    TrustState.FAILED: {TrustState.QUARANTINED},
}

ROLE_FOR_STATE = {
    TrustState.VERIFIED: "verifier",
    TrustState.VALIDATED: "validator",
    TrustState.CERTIFIED: "certifier",
}


def canonical_json(value: Any) -> str:
    return json.dumps(value, sort_keys=True, separators=(",", ":"), ensure_ascii=False)


def sha256(value: Any) -> str:
    payload = value if isinstance(value, str) else canonical_json(value)
    return hashlib.sha256(payload.encode("utf-8")).hexdigest()


@dataclass(frozen=True)
class Judgment:
    phase: str
    actor_id: str
    authority_role: str
    result: str
    evidence_hash: str
    observed_at: float = field(default_factory=time.time)

    def validate(self) -> None:
        if self.phase not in {"verification", "validation", "certification"}:
            raise TrustError(f"unsupported judgment phase: {self.phase}")
        if self.result not in {"pass", "fail"}:
            raise TrustError(f"unsupported judgment result: {self.result}")
        expected = {
            "verification": "verifier",
            "validation": "validator",
            "certification": "certifier",
        }[self.phase]
        if self.authority_role != expected:
            raise TrustError(f"{self.phase} requires {expected} authority")
        if not self.actor_id or not self.evidence_hash:
            raise TrustError("judgment requires actor_id and evidence_hash")


@dataclass
class TrustRecord:
    item_id: str
    payload_hash: str
    state: TrustState = TrustState.INGRESS
    judgments: list[Judgment] = field(default_factory=list)
    ledger: list[dict[str, Any]] = field(default_factory=list)
    qubex_1: str | None = None
    qubex_2: str | None = None
    vera_result: str | None = None

    def _append(self, event: str, details: dict[str, Any]) -> dict[str, Any]:
        previous_hash = self.ledger[-1]["record_hash"] if self.ledger else "GENESIS"
        body = {
            "event_id": str(uuid.uuid4()),
            "item_id": self.item_id,
            "event": event,
            "state": self.state.value,
            "occurred_at": time.time(),
            "previous_hash": previous_hash,
            "details": details,
        }
        record = {**body, "record_hash": sha256(body)}
        self.ledger.append(record)
        return record

    def transition(self, target: TrustState, *, actor_id: str, reason: str) -> dict[str, Any]:
        allowed = ALLOWED_TRANSITIONS.get(self.state, set())
        if target not in allowed:
            raise TrustError(f"illegal trust transition {self.state.value}->{target.value}")
        if target in ROLE_FOR_STATE:
            required_role = ROLE_FOR_STATE[target]
            matching = [j for j in self.judgments if j.authority_role == required_role and j.result == "pass"]
            if not matching:
                raise TrustError(f"missing independent {required_role} pass")
        if target == TrustState.ACTIVE:
            self._assert_activation_ready()
        previous = self.state
        self.state = target
        return self._append("TRUST_TRANSITION", {"from": previous.value, "to": target.value, "actor_id": actor_id, "reason": reason})

    def submit_judgment(self, judgment: Judgment) -> dict[str, Any]:
        judgment.validate()
        if judgment.actor_id in {j.actor_id for j in self.judgments}:
            raise TrustError("same actor cannot occupy multiple trust roles for one cycle")
        if judgment.result == "fail":
            self.judgments.append(judgment)
            if self.state not in {TrustState.QUARANTINED, TrustState.FAILED}:
                if TrustState.QUARANTINED in ALLOWED_TRANSITIONS.get(self.state, set()):
                    self.transition(TrustState.QUARANTINED, actor_id=judgment.actor_id, reason=f"{judgment.phase} failed")
            return self._append("JUDGMENT_FAIL", judgment.__dict__)
        expected_state = {
            "verification": TrustState.UNVERIFIED,
            "validation": TrustState.VERIFIED,
            "certification": TrustState.VALIDATED,
        }[judgment.phase]
        if self.state != expected_state:
            raise TrustError(f"{judgment.phase} judgment not allowed while state is {self.state.value}")
        self.judgments.append(judgment)
        target = {
            "verification": TrustState.VERIFIED,
            "validation": TrustState.VALIDATED,
            "certification": TrustState.CERTIFIED,
        }[judgment.phase]
        return self.transition(target, actor_id=judgment.actor_id, reason=f"{judgment.phase} passed")

    def set_qubex_results(self, qubex_1: str, qubex_2: str, *, actor_id: str = "QUBEX_PAIR") -> dict[str, Any]:
        if qubex_1 not in {"pass", "fail"} or qubex_2 not in {"pass", "fail"}:
            raise TrustError("Qubex results must be pass or fail")
        self.qubex_1, self.qubex_2 = qubex_1, qubex_2
        if qubex_1 != qubex_2 or qubex_1 != "pass":
            if self.state not in {TrustState.QUARANTINED, TrustState.FAILED} and TrustState.QUARANTINED in ALLOWED_TRANSITIONS.get(self.state, set()):
                self.transition(TrustState.QUARANTINED, actor_id=actor_id, reason="Qubex disagreement or failure")
        return self._append("QUBEX_PAIR_RESULT", {"qubex_1": qubex_1, "qubex_2": qubex_2})

    def vera_arbitrate(self, result: str, *, actor_id: str = "VERA") -> dict[str, Any]:
        if result not in {"pass", "fail"}:
            raise TrustError("VERA result must be pass or fail")
        self.vera_result = result
        if result == "fail" and self.state not in {TrustState.QUARANTINED, TrustState.FAILED} and TrustState.QUARANTINED in ALLOWED_TRANSITIONS.get(self.state, set()):
            self.transition(TrustState.QUARANTINED, actor_id=actor_id, reason="VERA arbitration failed")
        return self._append("VERA_ARBITRATION", {"result": result})

    def activate(self, *, actor_id: str = "SOVEREIGN_STITCH_GATE") -> dict[str, Any]:
        return self.transition(TrustState.ACTIVE, actor_id=actor_id, reason="all independent gates satisfied")

    def _assert_activation_ready(self) -> None:
        if self.state != TrustState.CERTIFIED:
            raise TrustError("only CERTIFIED state can become ACTIVE")
        roles = [j.authority_role for j in self.judgments if j.result == "pass"]
        if roles != ["verifier", "validator", "certifier"]:
            raise TrustError("VERIFY->VALIDATE->CERTIFY sequence incomplete")
        actor_ids = [j.actor_id for j in self.judgments]
        if len(actor_ids) != len(set(actor_ids)):
            raise TrustError("trust roles are not independent")
        if (self.qubex_1, self.qubex_2) != ("pass", "pass"):
            raise TrustError("Qubex pair has not independently agreed")
        if self.vera_result != "pass":
            raise TrustError("VERA has not granted arbitration")

    def verify_ledger(self) -> bool:
        previous = "GENESIS"
        for record in self.ledger:
            body = {key: value for key, value in record.items() if key != "record_hash"}
            if record.get("previous_hash") != previous or record.get("record_hash") != sha256(body):
                return False
            previous = record["record_hash"]
        return True


def new_record(payload: Any, item_id: str | None = None) -> TrustRecord:
    record = TrustRecord(item_id=item_id or str(uuid.uuid4()), payload_hash=sha256(payload))
    record._append("INGRESS", {"payload_hash": record.payload_hash})
    record.transition(TrustState.UNVERIFIED, actor_id="SOVEREIGN_STITCH_GATE", reason="admitted to unverified staging")
    return record
