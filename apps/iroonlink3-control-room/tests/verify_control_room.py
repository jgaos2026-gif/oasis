from __future__ import annotations

from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def require(condition: bool, message: str) -> None:
    if not condition:
        raise AssertionError(message)


def main() -> None:
    index = (ROOT / "index.html").read_text(encoding="utf-8")
    script = (ROOT / "scripts" / "control-room.js").read_text(encoding="utf-8")
    style = (ROOT / "styles" / "control-room.css").read_text(encoding="utf-8")
    readme = (ROOT / "README.md").read_text(encoding="utf-8")
    topology = (ROOT / "data" / "jgaos_node_topology.json").read_text(encoding="utf-8")

    required_index_terms = [
        "JGAOS2026-GIF",
        "Control Room with Proof Controls",
        "External Action Lock",
        "COROLL Observation",
        "data-action=\"OWNER_DECISION\"",
        "data-action=\"QUARANTINE_NOTE\"",
        "data-action=\"PHOENIX_TRIAD_RESET\"",
        "data-action=\"OASIS_UNITY_SYNC\"",
        "data-action=\"OASIS_PRIME_SYNC\"",
        "data-action=\"AVA_BRICKOS_SYNC\"",
        "Open AVA",
        "id=\"avaThread\"",
        "id=\"avaMessage\"",
        "id=\"avaForm\"",
        "data-action=\"PHENOX_TRIO_SYNC\"",
        "data-action=\"STITCHBRIDGE_SYNC\"",
        "OASIS Unity Switchboard",
        "Clip Brick One",
        "data-action=\"BRICK_ONE_CLIP\"",
        "id=\"subsystemGrid\"",
        "id=\"brickSurfaceGrid\"",
        "id=\"programGrid\"",
        "T800-led node system",
        "scripts/control-room.js",
    ]
    for term in required_index_terms:
        require(term in index, f"index.html missing {term!r}")

    required_script_terms = [
        "jgaos2026gif.oneRoom.proofLedger.v1",
        "LOCAL_ONLY_NO_EXTERNAL_ACTION",
        "SHA-256",
        "validateLedger",
        "appendEvent",
        "renderSubsystems",
        "renderProgramIndex",
        "renderBrickOneClip",
        "getSubsystems",
        "getBrickOneClip",
        "PHOENIX_PATROL",
        "PHOENIX_TRIAD_RESET",
        "OASIS_PRIME_SYNC",
        "AVA_BRICKOS_SYNC",
        "OWNER_AVA_COMMUNICATION_OPEN_LOCAL",
        "AVA local communication opened",
        "jgaos2026gif.avaConversation.v1",
        "generateAvaReply",
        "renderAvaConversation",
        "submitAvaMessage",
        "PHENOX_TRIO_SYNC",
        "STITCHBRIDGE_SYNC",
    ]
    for term in required_script_terms:
        require(term in script, f"control-room.js missing {term!r}")

    require("http" not in index.lower().replace("http://127.0.0.1:8787", ""), "index should not depend on remote assets")
    require("radial-gradient" in style, "showmanship styling missing stage gradients")
    require("subsystem-grid" in style, "subsystem switchboard styling missing")
    require("program-grid" in style, "program inventory styling missing")
    require("ava-conversation" in style, "AVA conversation styling missing")
    require("ava-thread" in style, "AVA thread styling missing")
    require("grid-template-columns: repeat(auto-fit, minmax(132px, 1fr));" in style, "control buttons must wrap inside the rail")
    require("overflow-wrap: anywhere;" in style, "room labels and long status text must not overflow behind neighboring boxes")
    require("grid-template-columns: minmax(130px, 0.3fr) minmax(0, 1fr) minmax(180px, 0.35fr);" in style, "ledger details need a shrinkable text column")
    require("letter-spacing: 0;" in style, "display text should not use negative letter spacing")
    require("No payments, SMS, email" in readme, "README missing local boundary")
    require("/api/subsystems" in readme, "README missing subsystem endpoint")
    require("/api/brick-one-clip" in readme, "README missing Brick One clip endpoint")
    require("OASIS_UNITY_CONTROL_ROOM" in topology, "source topology missing OASIS unity room")
    require("STITCHBRIDGE_SYNC" in topology, "source topology missing StitchBridge control")
    require("open local owner communication" in topology, "AVA topology should allow open local owner communication")
    blocked_ava_boundary = "LOCAL_ASSISTIVE" + "_DECISION_SUPPORT_OWNER_APPROVAL_REQUIRED"
    require(blocked_ava_boundary not in script, "AVA script still uses approval-restricted communication")
    require((ROOT / "scripts" / "jgaos_protection_node.py").exists(), "protection node missing")
    require((ROOT / "WATCHDOG.ps1").exists(), "watchdog entrypoint missing")
    require((ROOT / "Verify-IROONLINK3.ps1").exists(), "verification launcher missing")
    require((ROOT / "data" / "jgaos_node_topology.json").exists(), "node topology missing")

    print("JGAOS2026-GIF One Room verification passed.")


if __name__ == "__main__":
    main()
