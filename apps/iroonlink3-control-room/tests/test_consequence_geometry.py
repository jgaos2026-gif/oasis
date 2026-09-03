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

    def test_logistic_fixture_detects_sensitive_initial_conditions(self):
        engine = GeometryOfConsequenceEngine(chaos_divergence_threshold=10.0, chaos_lyapunov_threshold=0.02)

        def logistic(x: float) -> float:
            return 3.9 * x * (1.0 - x)

        chaos = engine.analyze_chaos(
            initial_state=0.4,
            transition=logistic,
            perturbation=1e-8,
            steps=30,
            tipping_thresholds=(0.5,),
        )
        self.assertTrue(chaos.unstable)
        self.assertGreater(chaos.normalized_divergence, 10.0)
        self.assertEqual(chaos.spine_reference()["evidence_class"], "SIMULATION")
        self.assertFalse(chaos.spine_reference()["raw_payload_enters_spine"])

    def test_stable_contracting_system_does_not_report_chaos(self):
        engine = GeometryOfConsequenceEngine(chaos_divergence_threshold=10.0, chaos_lyapunov_threshold=0.02)
        chaos = engine.analyze_chaos(
            initial_state=10.0,
            transition=lambda x: 0.5 * x,
            perturbation=1e-6,
            steps=20,
        )
        self.assertFalse(chaos.unstable)
        self.assertLess(chaos.lyapunov_style_rate, 0.0)

    def test_unstable_chaos_can_only_downgrade_recommendation(self):
        engine = GeometryOfConsequenceEngine(min_confidence=0.0, chaos_divergence_threshold=10.0, chaos_lyapunov_threshold=0.02)
        decision = DecisionInput(
            decision_id="chaos-guard",
            hypothesis="Small reversible pricing test",
            decision_class=DecisionClass.LINEAR_RIPPLE,
            scenarios=(Scenario("base", 1.0, 100.0),),
            evidence_count=100,
            sensitivity_score=0.0,
            reversible=True,
        )
        base = engine.evaluate(decision)
        self.assertEqual(base.recommendation, Recommendation.RECOMMEND)
        chaos = engine.analyze_chaos(
            initial_state=0.4,
            transition=lambda x: 3.9 * x * (1.0 - x),
            perturbation=1e-8,
            steps=30,
        )
        guarded = engine.apply_chaos_guard(decision=decision, decision_result=base, chaos_result=chaos)
        self.assertEqual(guarded.recommendation, Recommendation.CONTROLLED_TEST)
        self.assertIn("CHAOS_SENSITIVITY_DETECTED", guarded.reason_codes)

    def test_unstable_irreversible_action_is_held(self):
        engine = GeometryOfConsequenceEngine(min_confidence=0.0, chaos_divergence_threshold=10.0, chaos_lyapunov_threshold=0.02)
        decision = DecisionInput(
            decision_id="irreversible-chaos",
            hypothesis="Irreversible expansion",
            decision_class=DecisionClass.LINEAR_RIPPLE,
            scenarios=(Scenario("base", 1.0, 100.0),),
            evidence_count=100,
            sensitivity_score=0.0,
            reversible=False,
        )
        base = engine.evaluate(decision)
        chaos = engine.analyze_chaos(
            initial_state=0.4,
            transition=lambda x: 3.9 * x * (1.0 - x),
            perturbation=1e-8,
            steps=30,
        )
        guarded = engine.apply_chaos_guard(decision=decision, decision_result=base, chaos_result=chaos)
        self.assertEqual(guarded.recommendation, Recommendation.HOLD)

    def test_tipping_point_crossing_marks_instability(self):
        engine = GeometryOfConsequenceEngine(chaos_divergence_threshold=1e9, chaos_lyapunov_threshold=10.0)
        chaos = engine.analyze_chaos(
            initial_state=0.499999,
            transition=lambda x: x + 0.000001,
            perturbation=0.000002,
            steps=2,
            tipping_thresholds=(0.5,),
        )
        self.assertTrue(chaos.unstable)
        self.assertIn(0.5, chaos.tipping_points_crossed)

    def test_attractor_period_is_detected_for_fixed_point(self):
        engine = GeometryOfConsequenceEngine()
        chaos = engine.analyze_chaos(
            initial_state=1.0,
            transition=lambda _x: 0.25,
            perturbation=1e-6,
            steps=12,
            attractor_tolerance=1e-9,
        )
        self.assertEqual(chaos.attractor_period, 1)

    def test_nonfinite_transition_fails_closed(self):
        engine = GeometryOfConsequenceEngine()
        with self.assertRaises(ConsequenceError):
            engine.analyze_chaos(
                initial_state=1.0,
                transition=lambda _x: float("nan"),
                steps=4,
            )


if __name__ == "__main__":
    unittest.main()
