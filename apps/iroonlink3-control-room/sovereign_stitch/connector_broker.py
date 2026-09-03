from __future__ import annotations

import hashlib
import json
import time
import uuid
from dataclasses import dataclass, field
from typing import Any


class ConnectorDenied(RuntimeError):
    pass


READ_ONLY_ACTIONS = {"status.read", "proof.read", "topology.read", "health.read"}
WRITE_ACTIONS = {"proof.append", "request.submit", "checkpoint.request"}
FORBIDDEN_ACTIONS = {"spine.raw.write", "trust.promote", "certify.self", "credential.export"}


def _sha(value: Any) -> str:
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"), default=str).encode("utf-8")).hexdigest()


@dataclass(frozen=True)
class Capability:
    connector_id: str
    subject_id: str
    source: str
    destination: str
    actions: tuple[str, ...]
    issued_at: float
    expires_at: float
    correlation_id: str
    capability_id: str = field(default_factory=lambda: str(uuid.uuid4()))

    def allows(self, action: str, now: float | None = None) -> bool:
        now = time.time() if now is None else now
        return self.issued_at <= now < self.expires_at and action in self.actions


class SovereignConnectorBroker:
    def __init__(self, *, max_ttl_seconds: int = 300) -> None:
        self.max_ttl_seconds = max_ttl_seconds
        self.audit: list[dict[str, Any]] = []

    def issue_capability(
        self,
        *,
        connector_id: str,
        subject_id: str,
        source: str,
        destination: str,
        actions: list[str] | tuple[str, ...],
        ttl_seconds: int = 60,
        correlation_id: str | None = None,
    ) -> Capability:
        requested = tuple(dict.fromkeys(actions))
        if not requested:
            raise ConnectorDenied("capability must declare at least one action")
        if any(action in FORBIDDEN_ACTIONS for action in requested):
            raise ConnectorDenied("forbidden action requested")
        if ttl_seconds <= 0 or ttl_seconds > self.max_ttl_seconds:
            raise ConnectorDenied("capability TTL outside policy")
        now = time.time()
        capability = Capability(
            connector_id=connector_id,
            subject_id=subject_id,
            source=source,
            destination=destination,
            actions=requested,
            issued_at=now,
            expires_at=now + ttl_seconds,
            correlation_id=correlation_id or str(uuid.uuid4()),
        )
        self._record("CAPABILITY_ISSUED", capability, {"actions": list(requested), "ttl_seconds": ttl_seconds})
        return capability

    def authorize(self, capability: Capability, *, action: str, payload: Any = None, now: float | None = None) -> dict[str, Any]:
        if action in FORBIDDEN_ACTIONS:
            self._record("CONNECTOR_DENIED", capability, {"action": action, "reason": "forbidden_action"})
            raise ConnectorDenied("action is constitutionally forbidden")
        if not capability.allows(action, now=now):
            self._record("CONNECTOR_DENIED", capability, {"action": action, "reason": "missing_or_expired_capability"})
            raise ConnectorDenied("missing or expired capability")
        if action in WRITE_ACTIONS and capability.source == "AVA":
            # AVA may request writes but can never write trust state or Spine contents directly.
            if action != "request.submit":
                self._record("CONNECTOR_DENIED", capability, {"action": action, "reason": "ava_write_boundary"})
                raise ConnectorDenied("AVA is limited to request.submit for write-class operations")
        envelope = {
            "connector_id": capability.connector_id,
            "capability_id": capability.capability_id,
            "subject_id": capability.subject_id,
            "source": capability.source,
            "destination": capability.destination,
            "action": action,
            "correlation_id": capability.correlation_id,
            "payload_hash": _sha(payload),
            "authorized_at": time.time(),
            "raw_payload_enters_spine": False,
        }
        envelope["evidence_hash"] = _sha(envelope)
        self.audit.append(envelope)
        return envelope

    def _record(self, event: str, capability: Capability, details: dict[str, Any]) -> None:
        body = {
            "event": event,
            "capability_id": capability.capability_id,
            "connector_id": capability.connector_id,
            "subject_id": capability.subject_id,
            "source": capability.source,
            "destination": capability.destination,
            "correlation_id": capability.correlation_id,
            "occurred_at": time.time(),
            "details": details,
        }
        body["evidence_hash"] = _sha(body)
        self.audit.append(body)
