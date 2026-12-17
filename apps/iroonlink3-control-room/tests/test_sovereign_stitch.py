from __future__ import annotations

import copy
import sys
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from sovereign_stitch.brick1_clip import (
    Brick1Clip,
    Brick1Error,
    Brick1ExceptionState,
    Brick1Request,
)
from sovereign_stitch.connector_broker import ConnectorDenied, SovereignConnectorBroker
from sovereign_stitch.trust_engine import Judgment, TrustError, TrustState, new_record


class TrustEngineNegativeControls(unittest.TestCase):
    def test_unverified_cannot_jump_to_active(self):
        record = new_record({"signal": "x"})
        with self.assertRaises(TrustError):
            record.transition(TrustState.ACTIVE, actor_id="attacker", reason="skip")

    def test_same_actor_cannot_self_certify_multiple_roles(self):
        record = new_record({"signal": "x"})
        record.submit_judgment(Judgment("verification", "actor-1", "verifier", "pass", "v1"))
        with self.assertRaises(TrustError):
            record.submit_judgment(Judgment("validation", "actor-1", "validator", "pass", "v2"))

    def test_activation_requires_qubex_and_vera(self):
        record = new_record({"signal": "x"})
        record.submit_judgment(Judgment("verification", "v", "verifier", "pass", "e1"))
        record.submit_judgment(Judgment("validation", "a", "validator", "pass", "e2"))
        record.submit_judgment(Judgment("certification", "c", "certifier", "pass", "e3"))
        with self.assertRaises(TrustError):
            record.activate()

    def test_qubex_disagreement_quarantines(self):
        record = new_record({"signal": "x"})
        record.set_qubex_results("pass", "fail")
        self.assertEqual(record.state, TrustState.QUARANTINED)

    def test_happy_path_requires_all_independent_gates(self):
        record = new_record({"signal": "x"})
        record.submit_judgment(Judgment("verification", "v", "verifier", "pass", "e1"))
        record.submit_judgment(Judgment("validation", "a", "validator", "pass", "e2"))
        record.submit_judgment(Judgment("certification", "c", "certifier", "pass", "e3"))
        record.set_qubex_results("pass", "pass")
        record.vera_arbitrate("pass")
        record.activate()
        self.assertEqual(record.state, TrustState.ACTIVE)
        self.assertTrue(record.verify_ledger())

    def test_forged_ledger_predecessor_is_detected(self):
        record = new_record({"signal": "x"})
        forged = copy.deepcopy(record.ledger)
        forged[-1]["previous_hash"] = "FORGED"
        record.ledger = forged
        self.assertFalse(record.verify_ledger())


class ConnectorNegativeControls(unittest.TestCase):
    def test_forbidden_connector_write_is_denied(self):
        broker = SovereignConnectorBroker()
        with self.assertRaises(ConnectorDenied):
            broker.issue_capability(
                connector_id="AVA_TO_STITCH",
                subject_id="ava",
                source="AVA",
                destination="SOVEREIGN_STITCH",
                actions=["spine.raw.write"],
            )

    def test_ava_cannot_directly_append_proof(self):
        broker = SovereignConnectorBroker()
        cap = broker.issue_capability(
            connector_id="AVA_TO_STITCH",
            subject_id="ava",
            source="AVA",
            destination="SOVEREIGN_STITCH",
            actions=["proof.append"],
        )
        with self.assertRaises(ConnectorDenied):
            broker.authorize(cap, action="proof.append", payload={"x": 1})

    def test_expired_capability_fails_closed(self):
        broker = SovereignConnectorBroker()
        cap = broker.issue_capability(
            connector_id="STITCH_TO_OASIS",
            subject_id="stitch",
            source="SOVEREIGN_STITCH",
            destination="OASIS",
            actions=["status.read"],
            ttl_seconds=1,
        )
        with self.assertRaises(ConnectorDenied):
            broker.authorize(cap, action="status.read", now=cap.expires_at + 1)

    def test_authorized_crossing_never_places_raw_payload_in_spine(self):
        broker = SovereignConnectorBroker()
        cap = broker.issue_capability(
            connector_id="STITCH_TO_OASIS",
            subject_id="stitch",
            source="SOVEREIGN_STITCH",
            destination="OASIS",
            actions=["proof.read"],
        )
        envelope = broker.authorize(cap, action="proof.read", payload={"private": "payload"})
        self.assertFalse(envelope["raw_payload_enters_spine"])
        self.assertIn("payload_hash", envelope)
        self.assertNotIn("private", str(envelope))


class Brick1ClipNegativeControls(unittest.TestCase):
    def test_ava_can_submit_governed_operating_request(self):
        clip = Brick1Clip()
        envelope = clip.submit_ava_request(
            Brick1Request(
                order_id="order-ref-1",
                action="START_PRODUCTION",
                correlation_id="corr-1",
                payload={"private_customer_brief": "must not cross"},
            )
        )
        self.assertEqual(envelope["action"], "request.submit")
        self.assertFalse(envelope["raw_payload_enters_spine"])
        self.assertNotIn("private_customer_brief", str(envelope))
        self.assertNotIn("must not cross", str(envelope))

    def test_ava_cannot_request_unsupported_direct_authority(self):
        clip = Brick1Clip()
        with self.assertRaises(Brick1Error):
            clip.submit_ava_request(
                Brick1Request(
                    order_id="order-ref-1",
                    action="CERTIFY",
                    correlation_id="corr-2",
                    payload={},
                )
            )

    def test_ava_can_open_routine_waiting_payment_exception(self):
        clip = Brick1Clip()
        envelope = clip.open_ava_exception(
            order_id="order-ref-2",
            state=Brick1ExceptionState.WAITING_PAYMENT,
            correlation_id="corr-3",
            code="DEPOSIT_PENDING",
        )
        self.assertEqual(envelope["action"], "request.submit")
        self.assertFalse(envelope["raw_payload_enters_spine"])

    def test_ava_cannot_unilaterally_quarantine_as_routine_exception(self):
        clip = Brick1Clip()
        with self.assertRaises(Brick1Error):
            clip.open_ava_exception(
                order_id="order-ref-3",
                state=Brick1ExceptionState.QUARANTINED,
                correlation_id="corr-4",
                code="PAYMENT_ANOMALY",
            )

    def test_high_risk_exception_is_escalation_request_not_promotion(self):
        clip = Brick1Clip()
        envelope = clip.request_high_risk_exception(
            order_id="order-ref-4",
            state=Brick1ExceptionState.OWNER_REVIEW,
            correlation_id="corr-5",
            code="UNKNOWN_FINANCIAL_EXCEPTION",
        )
        self.assertEqual(envelope["action"], "request.submit")
        self.assertFalse(envelope["raw_payload_enters_spine"])

    def test_ava_self_certification_remains_forbidden(self):
        clip = Brick1Clip()
        clip.forbid_direct_certification()


if __name__ == "__main__":
    unittest.main()
