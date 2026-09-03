from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from sovereign_stitch.brick1_clip import Brick1Clip
from sovereign_stitch.consequence_geometry import (
    ConsequenceError,
    DecisionClass,
    DecisionInput,
    GeometryOfConsequenceEngine,
    Recommendation,
    Scenario,
    bayesian_update,
)


class GeometryOfConsequenceTests(unittest.TestCase):
    def test_positive_ev_with_catastrophic_downside_is_vetoed(self):
        engine = GeometryOfConsequenceEngine(min_confidence=0.0)
        result = engine.evaluate(
            DecisionInput(
                decision_id="price-cut-1",
                hypothesis="Lower price increases total profit",
                decision_class=DecisionClass.NONLINEAR_SENSITIVITY,
                scenarios=(
                    Scenario("upside", 0.95, 1000.0),
                    Scenario("catastrophe", 0.05, -10000.0),
                ),
                evidence_count=40,
                sensitivity_score=0.3,
                catastrophic_loss_threshold=5000.0,
            )
        )
        self.assertGreater(result.expected_value, 0.0)
        self.assertEqual(result.recommendation, Recommendation.VETO)
        self.assertIn("CATASTROPHIC_DOWNSIDE", result.reason_codes)

    def test_low_confidence_positive_ev_is_hold(self):
        engine = GeometryOfConsequenceEngine(min_confidence=0.70)
        result = engine.evaluate(
            DecisionInput(
                decision_id="new-script",
                hypothesis="New script improves close rate",
                decision_class=DecisionClass.LINEAR_RIPPLE,
                scenarios=(
                    Scenario("works", 0.6, 100.0),
                    Scenario("fails", 0.4, -10.0),
                ),
                evidence_count=0,
                sensitivity_score=0.1,
            )
        )
        self.assertGreater(result.expected_value, 0.0)
        self.assertEqual(result.recommendation, Recommendation.HOLD)

    def test_high_sensitivity_reversible_action_becomes_controlled_test(self):
        engine = GeometryOfConsequenceEngine(min_confidence=0.0, max_sensitivity_for_recommend=0.5)
        result = engine.evaluate(
            DecisionInput(
                decision_id="referral-note",
                hypothesis="Personal thank-you note increases referrals",
                decision_class=DecisionClass.NONLINEAR_SENSITIVITY,
                scenarios=(
                    Scenario("upside", 0.5, 300.0),
                    Scenario("flat", 0.5, 0.0),
                ),
                evidence_count=20,
                sensitivity_score=0.9,
                reversible=True,
                referrals_per_customer=2.0,
                referral_conversion_rate=0.6,
            )
        )
        self.assertEqual(result.recommendation, Recommendation.CONTROLLED_TEST)
        self.assertGreater(result.network_coefficient, 1.0)

    def test_probabilities_must_sum_to_one(self):
        engine = GeometryOfConsequenceEngine()
        with self.assertRaises(ConsequenceError):
            engine.evaluate(
                DecisionInput(
                    decision_id="bad-probabilities",
                    hypothesis="tampered model",
                    decision_class=DecisionClass.HIGH_UNCERTAINTY,
                    scenarios=(Scenario("a", 0.8, 1.0), Scenario("b", 0.8, 1.0)),
                )
            )

    def test_bayesian_update_moves_toward_observed_rate(self):
        posterior = bayesian_update(
            prior_probability=0.40,
            prior_strength=10.0,
            successes=2,
            trials=10,
        )
        self.assertLess(posterior, 0.40)
        self.assertGreater(posterior, 0.20)

    def test_spine_reference_contains_no_raw_hypothesis_or_customer_data(self):
        engine = GeometryOfConsequenceEngine(min_confidence=0.0)
        decision = DecisionInput(
            decision_id="customer-quote",
            hypothesis="Sensitive customer narrative must remain local",
            decision_class=DecisionClass.LINEAR_RIPPLE,
            scenarios=(Scenario("base", 1.0, 10.0),),
            evidence_count=20,
            metadata={"customer_email": "private@example.com", "brief": "secret"},
        )
        result = engine.evaluate(decision)
        ref = result.spine_reference()
        self.assertFalse(ref["raw_payload_enters_spine"])
        self.assertNotIn("private@example.com", str(ref))
        self.assertNotIn("secret", str(ref))
        self.assertNotIn(decision.hypothesis, str(ref))

    def test_brick1_analysis_submits_reference_only_not_action_execution(self):
        clip = Brick1Clip(consequence_engine=GeometryOfConsequenceEngine(min_confidence=0.0))
        decision = DecisionInput(
            decision_id="brick1-growth-test",
            hypothesis="Controlled campaign can increase qualified leads",
            decision_class=DecisionClass.NETWORK_PROPAGATION,
            scenarios=(
                Scenario("up", 0.6, 500.0, first_order=("lead volume rises",), second_order=("production load rises",), third_order=("QA capacity tightens",)),
                Scenario("flat", 0.4, -50.0),
            ),
            evidence_count=20,
            referrals_per_customer=2.0,
            referral_conversion_rate=0.6,
            sensitivity_score=0.2,
        )
        result, envelope = clip.analyze_consequence(
            order_id="order-ref",
            correlation_id="corr-consequence",
            decision=decision,
        )
        self.assertIn(result.recommendation, set(Recommendation))
        self.assertEqual(envelope["action"], "request.submit")
        self.assertFalse(envelope["raw_payload_enters_spine"])
        self.assertNotIn("qualified leads", str(envelope))


if __name__ == "__main__":
    unittest.main()
