from __future__ import annotations

import hashlib
import json
import math
from dataclasses import dataclass, field, replace
from enum import Enum
from typing import Any, Callable, Iterable


class ConsequenceError(ValueError):
    pass


class DecisionClass(str, Enum):
    LINEAR_RIPPLE = "LINEAR_RIPPLE"
    NETWORK_PROPAGATION = "NETWORK_PROPAGATION"
    NONLINEAR_SENSITIVITY = "NONLINEAR_SENSITIVITY"
    HIGH_UNCERTAINTY = "HIGH_UNCERTAINTY"


class Recommendation(str, Enum):
    RECOMMEND = "RECOMMEND"
    CONTROLLED_TEST = "CONTROLLED_TEST"
    HOLD = "HOLD"
    VETO = "VETO"


@dataclass(frozen=True)
class Scenario:
    name: str
    probability: float
    payoff: float
    first_order: tuple[str, ...] = ()
    second_order: tuple[str, ...] = ()
    third_order: tuple[str, ...] = ()


@dataclass(frozen=True)
class DecisionInput:
    decision_id: str
    hypothesis: str
    decision_class: DecisionClass
    scenarios: tuple[Scenario, ...]
    direct_cost: float = 0.0
    evidence_count: int = 0
    prior_probability: float = 0.5
    prior_strength: float = 2.0
    referrals_per_customer: float = 0.0
    referral_conversion_rate: float = 0.0
    sensitivity_score: float = 0.0
    reversible: bool = True
    catastrophic_loss_threshold: float | None = None
    metadata: dict[str, Any] = field(default_factory=dict)


@dataclass(frozen=True)
class DecisionResult:
    decision_id: str
    decision_class: DecisionClass
    expected_value: float
    network_coefficient: float
    worst_case_payoff: float
    best_case_payoff: float
    sensitivity_score: float
    confidence: float
    recommendation: Recommendation
    reason_codes: tuple[str, ...]
    first_order_effects: tuple[str, ...]
    second_order_effects: tuple[str, ...]
    third_order_effects: tuple[str, ...]
    evidence_hash: str

    def spine_reference(self) -> dict[str, Any]:
        """Return a reference-only envelope safe for the Sovereign Stitch boundary."""
        return {
            "decision_id": self.decision_id,
            "decision_class": self.decision_class.value,
            "expected_value": self.expected_value,
            "network_coefficient": self.network_coefficient,
            "sensitivity_score": self.sensitivity_score,
            "confidence": self.confidence,
            "recommendation": self.recommendation.value,
            "reason_codes": list(self.reason_codes),
            "evidence_hash": self.evidence_hash,
            "raw_payload_enters_spine": False,
        }


@dataclass(frozen=True)
class ChaosResult:
    """Simulation evidence describing sensitivity to nearby initial conditions.

    This is not a market prediction and carries no execution or certification authority.
    """

    steps: int
    perturbation: float
    initial_distance: float
    final_distance: float
    max_distance: float
    normalized_divergence: float
    lyapunov_style_rate: float
    tipping_points_crossed: tuple[float, ...]
    attractor_period: int | None
    unstable: bool
    evidence_hash: str

    def spine_reference(self) -> dict[str, Any]:
        return {
            "steps": self.steps,
            "normalized_divergence": self.normalized_divergence,
            "lyapunov_style_rate": self.lyapunov_style_rate,
            "tipping_points_crossed": list(self.tipping_points_crossed),
            "attractor_period": self.attractor_period,
            "unstable": self.unstable,
            "evidence_hash": self.evidence_hash,
            "evidence_class": "SIMULATION",
            "raw_payload_enters_spine": False,
        }


def _canonical_hash(value: Any) -> str:
    encoded = json.dumps(value, sort_keys=True, separators=(",", ":"), default=str).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


def bayesian_update(*, prior_probability: float, prior_strength: float, successes: int, trials: int) -> float:
    """Beta-Bernoulli posterior mean using an interpretable prior strength."""
    if not 0.0 <= prior_probability <= 1.0:
        raise ConsequenceError("prior_probability must be between 0 and 1")
    if prior_strength <= 0:
        raise ConsequenceError("prior_strength must be positive")
    if trials < 0 or successes < 0 or successes > trials:
        raise ConsequenceError("invalid observation counts")
    alpha = prior_probability * prior_strength + successes
    beta = (1.0 - prior_probability) * prior_strength + (trials - successes)
    return alpha / (alpha + beta)


class GeometryOfConsequenceEngine:
    """Evidence-bounded consequence and chaos-sensitivity analysis for AVA.

    This module produces recommendations and simulation evidence only. It has no
    authority to execute, certify, validate, or promote trust state.
    """

    def __init__(
        self,
        *,
        min_confidence: float = 0.60,
        max_sensitivity_for_recommend: float = 0.70,
        controlled_test_ev_floor: float = 0.0,
        probability_tolerance: float = 1e-6,
        chaos_divergence_threshold: float = 25.0,
        chaos_lyapunov_threshold: float = 0.05,
    ) -> None:
        if not 0 <= min_confidence <= 1:
            raise ConsequenceError("min_confidence outside [0,1]")
        if not 0 <= max_sensitivity_for_recommend <= 1:
            raise ConsequenceError("max_sensitivity_for_recommend outside [0,1]")
        if chaos_divergence_threshold <= 1:
            raise ConsequenceError("chaos_divergence_threshold must be greater than 1")
        self.min_confidence = min_confidence
        self.max_sensitivity_for_recommend = max_sensitivity_for_recommend
        self.controlled_test_ev_floor = controlled_test_ev_floor
        self.probability_tolerance = probability_tolerance
        self.chaos_divergence_threshold = chaos_divergence_threshold
        self.chaos_lyapunov_threshold = chaos_lyapunov_threshold

    def evaluate(self, decision: DecisionInput) -> DecisionResult:
        self._validate(decision)

        expected_value = sum(s.probability * s.payoff for s in decision.scenarios) - decision.direct_cost
        worst_case = min(s.payoff for s in decision.scenarios) - decision.direct_cost
        best_case = max(s.payoff for s in decision.scenarios) - decision.direct_cost
        network_k = decision.referrals_per_customer * decision.referral_conversion_rate
        confidence = self._confidence(decision)
        reasons: list[str] = []

        catastrophic = (
            decision.catastrophic_loss_threshold is not None
            and worst_case <= -abs(decision.catastrophic_loss_threshold)
        )

        if catastrophic:
            recommendation = Recommendation.VETO
            reasons.append("CATASTROPHIC_DOWNSIDE")
        elif confidence < self.min_confidence:
            recommendation = Recommendation.HOLD
            reasons.append("INSUFFICIENT_EVIDENCE_CONFIDENCE")
        elif expected_value < 0:
            recommendation = Recommendation.HOLD
            reasons.append("NEGATIVE_EXPECTED_VALUE")
        elif decision.sensitivity_score > self.max_sensitivity_for_recommend:
            if decision.reversible and expected_value > self.controlled_test_ev_floor:
                recommendation = Recommendation.CONTROLLED_TEST
                reasons.append("HIGH_SENSITIVITY_TEST_ONLY")
            else:
                recommendation = Recommendation.HOLD
                reasons.append("HIGH_SENSITIVITY")
        elif decision.decision_class == DecisionClass.HIGH_UNCERTAINTY:
            recommendation = Recommendation.CONTROLLED_TEST if decision.reversible else Recommendation.HOLD
            reasons.append("HIGH_UNCERTAINTY")
        elif decision.reversible and expected_value > self.controlled_test_ev_floor and confidence < 0.80:
            recommendation = Recommendation.CONTROLLED_TEST
            reasons.append("POSITIVE_ASYMMETRY_TEST_FIRST")
        else:
            recommendation = Recommendation.RECOMMEND
            reasons.append("EVIDENCE_BOUNDED_POSITIVE_EV")

        if network_k > 1.0:
            reasons.append("NETWORK_K_ABOVE_ONE")
        if worst_case < 0:
            reasons.append("DOWNSIDE_PRESENT")

        first_order = self._flatten_effects(decision.scenarios, "first_order")
        second_order = self._flatten_effects(decision.scenarios, "second_order")
        third_order = self._flatten_effects(decision.scenarios, "third_order")

        evidence_body = {
            "decision_id": decision.decision_id,
            "hypothesis": decision.hypothesis,
            "decision_class": decision.decision_class.value,
            "scenarios": [
                {
                    "name": s.name,
                    "probability": s.probability,
                    "payoff": s.payoff,
                    "first_order": list(s.first_order),
                    "second_order": list(s.second_order),
                    "third_order": list(s.third_order),
                }
                for s in decision.scenarios
            ],
            "direct_cost": decision.direct_cost,
            "prior_probability": decision.prior_probability,
            "prior_strength": decision.prior_strength,
            "evidence_count": decision.evidence_count,
            "network_k": network_k,
            "sensitivity_score": decision.sensitivity_score,
            "reversible": decision.reversible,
            "catastrophic_loss_threshold": decision.catastrophic_loss_threshold,
            "expected_value": expected_value,
            "confidence": confidence,
            "recommendation": recommendation.value,
            "reason_codes": reasons,
        }

        return DecisionResult(
            decision_id=decision.decision_id,
            decision_class=decision.decision_class,
            expected_value=expected_value,
            network_coefficient=network_k,
            worst_case_payoff=worst_case,
            best_case_payoff=best_case,
            sensitivity_score=decision.sensitivity_score,
            confidence=confidence,
            recommendation=recommendation,
            reason_codes=tuple(reasons),
            first_order_effects=first_order,
            second_order_effects=second_order,
            third_order_effects=third_order,
            evidence_hash=_canonical_hash(evidence_body),
        )

    def analyze_chaos(
        self,
        *,
        initial_state: float,
        transition: Callable[[float], float],
        perturbation: float = 1e-6,
        steps: int = 24,
        tipping_thresholds: tuple[float, ...] = (),
        attractor_tolerance: float = 1e-6,
        max_attractor_period: int = 8,
    ) -> ChaosResult:
        """Compare nearby deterministic trajectories to quantify forecast instability.

        The caller supplies the transition model. This function does not claim that a
        logistic map or any other toy dynamic is a literal market model.
        """
        if not math.isfinite(initial_state):
            raise ConsequenceError("initial_state must be finite")
        if perturbation <= 0 or not math.isfinite(perturbation):
            raise ConsequenceError("perturbation must be finite and positive")
        if steps < 2 or steps > 10000:
            raise ConsequenceError("steps must be between 2 and 10000")
        if attractor_tolerance <= 0:
            raise ConsequenceError("attractor_tolerance must be positive")
        if max_attractor_period < 1:
            raise ConsequenceError("max_attractor_period must be positive")

        a = float(initial_state)
        b = float(initial_state + perturbation)
        initial_distance = abs(b - a)
        if initial_distance == 0:
            raise ConsequenceError("perturbation did not change initial state")

        trajectory_a = [a]
        trajectory_b = [b]
        distances: list[float] = []
        tipping_crossed: set[float] = set()

        for _ in range(steps):
            a = float(transition(a))
            b = float(transition(b))
            if not math.isfinite(a) or not math.isfinite(b):
                raise ConsequenceError("transition produced non-finite state")
            trajectory_a.append(a)
            trajectory_b.append(b)
            distance = abs(b - a)
            distances.append(distance)
            for threshold in tipping_thresholds:
                if not math.isfinite(threshold):
                    raise ConsequenceError("tipping threshold must be finite")
                if (a < threshold <= b) or (b < threshold <= a):
                    tipping_crossed.add(float(threshold))

        final_distance = distances[-1]
        max_distance = max(distances)
        normalized_divergence = max_distance / initial_distance
        epsilon = max(initial_distance * 1e-12, 1e-15)
        lyapunov_style_rate = math.log(max(final_distance, epsilon) / initial_distance) / steps
        attractor_period = self._detect_attractor_period(
            trajectory_a,
            tolerance=attractor_tolerance,
            max_period=max_attractor_period,
        )

        unstable = (
            normalized_divergence >= self.chaos_divergence_threshold
            or lyapunov_style_rate >= self.chaos_lyapunov_threshold
            or bool(tipping_crossed)
        )
        evidence_body = {
            "steps": steps,
            "perturbation": perturbation,
            "initial_distance": initial_distance,
            "final_distance": final_distance,
            "max_distance": max_distance,
            "normalized_divergence": normalized_divergence,
            "lyapunov_style_rate": lyapunov_style_rate,
            "tipping_points_crossed": sorted(tipping_crossed),
            "attractor_period": attractor_period,
            "unstable": unstable,
        }
        return ChaosResult(
            steps=steps,
            perturbation=perturbation,
            initial_distance=initial_distance,
            final_distance=final_distance,
            max_distance=max_distance,
            normalized_divergence=normalized_divergence,
            lyapunov_style_rate=lyapunov_style_rate,
            tipping_points_crossed=tuple(sorted(tipping_crossed)),
            attractor_period=attractor_period,
            unstable=unstable,
            evidence_hash=_canonical_hash(evidence_body),
        )

    def apply_chaos_guard(
        self,
        *,
        decision: DecisionInput,
        decision_result: DecisionResult,
        chaos_result: ChaosResult,
    ) -> DecisionResult:
        """Downgrade an unstable forecast; chaos evidence can never upgrade authority."""
        reasons = list(decision_result.reason_codes)
        recommendation = decision_result.recommendation

        if chaos_result.unstable:
            if "CHAOS_SENSITIVITY_DETECTED" not in reasons:
                reasons.append("CHAOS_SENSITIVITY_DETECTED")
            if chaos_result.tipping_points_crossed and "TIPPING_POINT_CROSSED" not in reasons:
                reasons.append("TIPPING_POINT_CROSSED")
            if recommendation not in (Recommendation.VETO, Recommendation.HOLD):
                recommendation = Recommendation.CONTROLLED_TEST if decision.reversible else Recommendation.HOLD
        if chaos_result.lyapunov_style_rate >= self.chaos_lyapunov_threshold:
            if "POSITIVE_DIVERGENCE_RATE" not in reasons:
                reasons.append("POSITIVE_DIVERGENCE_RATE")

        combined_hash = _canonical_hash(
            {
                "decision_evidence_hash": decision_result.evidence_hash,
                "chaos_evidence_hash": chaos_result.evidence_hash,
                "recommendation": recommendation.value,
                "reason_codes": reasons,
            }
        )
        return replace(
            decision_result,
            recommendation=recommendation,
            reason_codes=tuple(reasons),
            evidence_hash=combined_hash,
        )

    def _validate(self, decision: DecisionInput) -> None:
        if not decision.decision_id or not decision.hypothesis:
            raise ConsequenceError("decision_id and hypothesis are required")
        if not decision.scenarios:
            raise ConsequenceError("at least one scenario is required")
        total_probability = 0.0
        for scenario in decision.scenarios:
            if not math.isfinite(scenario.probability) or not 0 <= scenario.probability <= 1:
                raise ConsequenceError("scenario probability outside [0,1]")
            if not math.isfinite(scenario.payoff):
                raise ConsequenceError("scenario payoff must be finite")
            total_probability += scenario.probability
        if abs(total_probability - 1.0) > self.probability_tolerance:
            raise ConsequenceError("scenario probabilities must sum to 1")
        if not 0 <= decision.prior_probability <= 1:
            raise ConsequenceError("prior_probability outside [0,1]")
        if decision.prior_strength <= 0:
            raise ConsequenceError("prior_strength must be positive")
        if decision.evidence_count < 0:
            raise ConsequenceError("evidence_count cannot be negative")
        if not 0 <= decision.referral_conversion_rate <= 1:
            raise ConsequenceError("referral_conversion_rate outside [0,1]")
        if decision.referrals_per_customer < 0:
            raise ConsequenceError("referrals_per_customer cannot be negative")
        if not 0 <= decision.sensitivity_score <= 1:
            raise ConsequenceError("sensitivity_score outside [0,1]")

    @staticmethod
    def _flatten_effects(scenarios: Iterable[Scenario], attr: str) -> tuple[str, ...]:
        seen: set[str] = set()
        ordered: list[str] = []
        for scenario in scenarios:
            for item in getattr(scenario, attr):
                if item not in seen:
                    seen.add(item)
                    ordered.append(item)
        return tuple(ordered)

    @staticmethod
    def _detect_attractor_period(trajectory: list[float], *, tolerance: float, max_period: int) -> int | None:
        if len(trajectory) < 6:
            return None
        tail = trajectory[-min(len(trajectory), 32):]
        for period in range(1, min(max_period, len(tail) // 2) + 1):
            comparisons = min(period * 3, len(tail) - period)
            if comparisons <= 0:
                continue
            if all(abs(tail[-1 - i] - tail[-1 - i - period]) <= tolerance for i in range(comparisons)):
                return period
        return None

    @staticmethod
    def _confidence(decision: DecisionInput) -> float:
        # Evidence count increases confidence asymptotically. Sensitivity reduces it.
        evidence_factor = 1.0 - math.exp(-decision.evidence_count / 12.0)
        prior_quality = 1.0 - abs(decision.prior_probability - 0.5)
        base = 0.35 + 0.50 * evidence_factor + 0.15 * prior_quality
        adjusted = base * (1.0 - 0.35 * decision.sensitivity_score)
        return max(0.0, min(1.0, adjusted))
