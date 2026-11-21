# OASIS Pavilion Defensive Foundation

This package installs a conservative, auditable Windows foundation for an HP Pavilion all-in-one with 8 GB RAM, a 1 TB internal SSD, and an optional 2 TB external SSD.

It implements the named OASIS roles as Windows automation:

- **IronLink3** — local heartbeat and health transport.
- **SB688 Integrity and Containment Spine** — integrity policy and fail-closed containment boundary. **Guardian Patrol** is an observation role; its evidence copies do not themselves isolate a live source.
- **SB689 Admission and Verification Gate** — validates identity, scope, policy, freshness, and authorization before a governed crossing. **Stitchbridge** is the unnumbered crossing interface, not the SB689 component identity.
- **SB670 Ledger** — append-only, hash-chained JSONL evidence.
- **Memory Braid (identifier pending registry reconciliation)** — current tier display and storage paths are a policy view; automatic HOT/WARM/COLD workload migration is not implemented or performance-validated.
- **Resource observation** — simple free-physical-memory threshold indicator; no commit/page-fault/disk-pressure diagnosis, validated system-wide RAM governor, or freeze-prevention claim.
- **Phoenix recovery prototype** — operator-triggered restore from locally hash-checked checkpoints; checkpoint authenticity is not independently signed or witnessed.
- **Node Brigades** — named software roles in the prototype; their labels do not imply independent agents, separate identities, or external certification.
- **One Control Room** — loopback-only interactive command, topology, pressure, proof, and recovery console at `http://127.0.0.1:7888/`.

## One-command install

Extract the ZIP, open **Windows PowerShell as Administrator** in the extracted folder, then run:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-OASIS-Pavilion.ps1
```

The installer adds PowerShell 7, Visual Studio Code, Git, Node.js LTS, and the Supabase CLI. Docker Desktop is deliberately optional because the full local Supabase stack is heavy for an 8 GB machine. Add `-InstallDocker` only when local Supabase containers are truly needed:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-OASIS-Pavilion.ps1 -InstallDocker
```

## Desktop app

After installation, launch the OASIS Control Room as a desktop window from the new shortcut on the desktop or by running:

```powershell
oasisctl desktop
```

The installer now deploys a packaged desktop build when present at `desktop-app\dist\OASIS Control Room-win32-x64`. It also creates Desktop and Start Menu launchers, and attempts to place a taskbar-pinned launcher link.

If no packaged build is present, `oasisctl desktop` falls back to the browser-shell mode.

## IROONLINK3 control-room import

The local JGAOS2026-GIF One Room control-room source is tracked under `apps/iroonlink3-control-room/`. It remains a local-first runtime with owner-gated requests and no automatic payments, messaging, deployment, connector action, or hack-back behavior.

Run its full verification suite from the repo root with:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\apps\iroonlink3-control-room\Verify-IROONLINK3.ps1
```

### Build desktop artifacts

From `desktop-app`:

```powershell
npm run dist
```

This creates the app folder output at:

`desktop-app\dist\OASIS Control Room-win32-x64\`

To generate a setup executable wrapper:

```powershell
npm run setup-exe
```

To build both in one step:

```powershell
npm run dist:all
```

Setup EXE output path:

`desktop-app\dist\OASIS-Control-Room-Setup.exe`

## Deploy

Deployment is the same installer flow: it lays down the OASIS foundation under `C:\OASIS`, registers the patrol and Control Room scheduled tasks, creates a local hash-chained ledger and a locally hash-checked checkpoint. These are not independently authenticated or externally witnessed recovery proofs.

If the external SSD is not connected during installation, connect it later and run:

```powershell
oasisctl configure-storage -Path E:\OASIS_BRAID
```

Replace `E:` with the actual external SSD letter.

To connect Pavilion to a ThinkTank through the governed Braid crossing:

```powershell
oasisctl connect-thinktank F:\THINKTANK_BRAID ThinkTank
```

This creates federated inbox/outbox/attestation folders on both sides, writes `state\federation-link.latest.json`, and records a `BraidFederationConnected` Bridge ledger event.

You can also wire it during install:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Install-OASIS-Pavilion.ps1 -ThinkTankBraidPath F:\THINKTANK_BRAID
```

## USB seed and one-button install

Build a full OASIS seed bundle onto a USB path with one command:

```powershell
oasisctl seed-usb E:\ OASIS-TreeSeed include-dist
```

This creates a timestamped seed folder on the USB with:

- Full OASIS package (`OASIS-Pavilion`)
- One-button launcher (`Install-OASIS-OneButton.cmd`)
- One-button PowerShell installer wrapper (`Install-OASIS-OneButton.ps1`)
- Growth map metadata (`Seed-Growth-Map.json`)

On the target machine, run `Install-OASIS-OneButton.cmd` as Administrator.

The seed follows a root/trunk/branch model:

- Root: contracts and federation policy
- Trunk: runtime and control room
- Branches: desktop app, supabase backend, federated braid nodes

Sensitive data remains local on each node; only governed proofs are federated through braid.

### One-shot deploy preparation

Run a single command to:

- Build a USB seed bundle
- Run readiness checks
- Run one-system and topology proof checks
- Emit a local readiness and hash-evidence report JSON under `state/`

```powershell
oasisctl deploy E:\ OASIS-TreeSeed include-dist
```

You can also run it without USB seeding to generate a local readiness and hash-evidence report:

```powershell
oasisctl deploy
```

## Daily controls

```powershell
oasisctl ready
oasisctl status
oasisctl patrol
oasisctl checkpoint
oasisctl scan quick
oasisctl scan full
oasisctl braid-put C:\path\large-file.zip cold
oasisctl braid-get <item-id> C:\destination
```

`oasisctl ready` runs a deployment-readiness audit and returns JSON with missing pieces and next actions.

## Multi-device Braid extension

When a reachable storage path exists (USB, SMB share, NAS sync folder, cloud-mounted drive), you can add additional nodes to the same governed Braid:

```powershell
oasisctl connect-node \\NAS01\BRAID\pixel8 Pixel8 Android
oasisctl connect-node \\NAS01\BRAID\iphone15 iPhone15 iPhone
oasisctl connect-node E:\BRAID\laptop-ops LaptopOps Laptop
oasisctl nodes
```

ThinkTank remains a named path:

```powershell
oasisctl connect-thinktank F:\THINKTANK_BRAID ThinkTank
```

If VINTEL has its own OASIS node, connect it directly:

```powershell
oasisctl connect-vintel \\VINTEL\BRAID\OASIS_BRAID
oasisctl braid-handshake issue VINTEL
oasisctl braid-handshake verify VINTEL
oasisctl one-system
oasisctl topology-proof
```

`one-system` returns whether every connected node is both handshake-verified and bound to the same `braid.unityId`.

`topology-proof` returns a formal Braided Computational Topology proof report over vertices, braid edges, and invariants from the federation contract.

### Proof handshake workflow

Issue a challenge, respond from the other side, then verify:

```powershell
oasisctl braid-handshake issue Pixel8
oasisctl braid-handshake respond Pixel8
oasisctl braid-handshake verify Pixel8
```

Verification writes an attestation file under that node's `attestations` folder and records a Bridge ledger event.

### Export proof bundles

Export current local evidence context (ledger heads, checkpoint certificate hash, contract hash, node state):

```powershell
oasisctl braid-proof Pixel8
oasisctl braid-proof Pixel8 \\NAS01\BRAID\proof-drop
```

This exports context and locally computed integrity evidence as JSON. It is not a cryptographic signature or independent third-party attestation.

### Continuous relay

To keep all connected nodes synchronized while paths are reachable:

```powershell
oasisctl braid-relay start
oasisctl braid-relay status
oasisctl braid-relay stop
```

Relay one specific node every 10 seconds:

```powershell
oasisctl braid-relay start Pixel8 10
```

Run a single sync sweep without background mode:

```powershell
oasisctl braid-relay once
oasisctl braid-relay once Pixel8
```

The relay writes status to `state\braid-relay.status.json` and records sync evidence into the Bridge ledger.

Recovery is never silently triggered by one alert:

```powershell
oasisctl phoenix sectional Runtime
oasisctl phoenix setback
oasisctl phoenix full
```

`full` restores only the OASIS foundation from a locally hash-checked checkpoint. The certificate is stored beside the checkpoint and is not independently authenticated, so it does not protect against an attacker who can rewrite the checkpoint and certificate together. It does not reset Windows or erase personal files. Windows System Restore remains a separate, human-approved recovery layer.

## Security boundary

“Offensive measures” means defensive threat hunting, containment, evidence capture, and hardening. This package does not attack other computers, persist in third-party systems, or purge evidence automatically.

Suspected drift is copied to an evidence folder and recorded in the local hash-chain ledger; the original is not isolated by this copy. Verification, validation, and certification are repeated checks in the same runtime, not independent witnesses. Microsoft Defender remains the malware authority.

## Supabase

Supabase is wired as the live backend for status snapshots and bridge evidence. The repo now includes the database migration under `supabase/migrations/` and PowerShell helpers in `runtime/`.

The supported Windows CLI installation uses Scoop. Verify it with:

```powershell
supabase --version
supabase --help
```

To publish to a live Supabase project, set these environment variables before running `oasisctl supabase push` or enabling automatic patrol publishing:

```powershell
$env:OASIS_SUPABASE_PROJECT_REF = 'your-project-ref'
$env:OASIS_SUPABASE_SERVICE_ROLE_KEY = 'your-service-role-key'
# Optional if you prefer a direct URL or a different region/domain.
$env:OASIS_SUPABASE_URL = 'https://your-project-ref.supabase.co'
```

An editable template is available at [.env.supabase.example](.env.supabase.example).

Then verify connectivity and publish a snapshot:

```powershell
oasisctl supabase ping
oasisctl supabase push
```

If you want the Control Room to publish after each patrol, set `supabase.autoPublishStatus` to `true` in `config/oasis.config.json`.

Local Supabase uses Docker and should be started only when needed. Do not expose its development services to the public internet.
