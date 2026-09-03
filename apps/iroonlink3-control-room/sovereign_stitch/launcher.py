from __future__ import annotations

import argparse
import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

HOST = "127.0.0.1"
PORT = 8788


def build_status(root: Path) -> dict:
    return {
        "system": "SOVEREIGN_STITCH_LOCAL_INTELLIGENCE",
        "boundary": "LOCAL_FIRST_VERIFICATION_FIRST",
        "host": HOST,
        "port": PORT,
        "room": "/room/sovereign-stitch",
        "ava_probe": "http://127.0.0.1:8770/",
        "trust_laws": [
            "NO_ACTIVE_STATE_BECOMES_TRUSTED_STATE_WITHOUT_VERIFICATION",
            "NOTHING_UNVERIFIED_TOUCHES_THE_CORE_SPINE",
            "NO_PREDICTION_BECOMES_ACTION_WITHOUT_VERIFICATION",
            "NO_SELF_CERTIFICATION",
            "FAILED_TESTS_REMAIN_VISIBLE",
        ],
        "components": ["SB688", "SB689", "SB699", "SB700", "VERA", "QUBEX_1", "QUBEX_2", "AVA", "GHOST_PHOENIX"],
        "runtime_root": str(root.resolve()),
        "external_actions_enabled": False,
        "public_listener": False,
    }


class Handler(BaseHTTPRequestHandler):
    status_payload: dict = {}

    def _json(self, code: int, payload: dict) -> None:
        body = json.dumps(payload, sort_keys=True).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        if self.path in {"/health", "/api/health"}:
            return self._json(200, {"ok": True, **self.status_payload})
        if self.path == "/room/sovereign-stitch":
            return self._json(200, self.status_payload)
        return self._json(404, {"error": "not found"})

    def log_message(self, *_args):
        return


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default="./runtime_home")
    parser.add_argument("--once", action="store_true")
    parser.add_argument("--port", type=int, default=PORT)
    args = parser.parse_args()

    root = Path(args.root)
    root.mkdir(parents=True, exist_ok=True)
    status = build_status(root)
    status["port"] = args.port
    (root / "sovereign_stitch_status.json").write_text(json.dumps(status, indent=2, sort_keys=True), encoding="utf-8")
    if args.once:
        print(json.dumps(status, sort_keys=True))
        return 0

    Handler.status_payload = status
    server = ThreadingHTTPServer((HOST, args.port), Handler)
    print(f"Sovereign Stitch listening on http://{HOST}:{args.port}/room/sovereign-stitch")
    server.serve_forever()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
