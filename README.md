# OASIS Pavilion Defensive Foundation

This package installs a conservative, auditable Windows foundation for an HP Pavilion all-in-one with 8 GB RAM, a 1 TB internal SSD, and an optional 2 TB external SSD.

It implements the named OASIS roles as Windows automation:

- **IronLink3** — local heartbeat and health transport.
- **SB688 Integrity and Containment Spine** — integrity policy and fail-closed containment boundary. **Guardian Patrol** is an observation role; its evidence copies do not themselves isolate a live source.
- **SB689 Admission and Verification Gate** — validates identity, scope, policy, freshness, and authorization before a governed crossing. **Stitchbridge** is the unnumbered crossing interface, not the SB689 component identity.
- **SB670 Ledger** — append-only, hash-chained JSONL evidence.
- **Memory Braid (identifier pending registry reconciliation)** — current tier display and storage paths are a policy view; automatic HOT/WARM/COLD workload migration is not implemented or performance-validated.
- **Resource observation** — simple free-physical-memory threshold indicator; no commit/page-fault/disk-pressure diagnosis, validated system-wide RAM governor, or freeze-prevention claim.
- **Phoenix recovery prototype** — operator-triggered restore from locally hash-checked checkpoints with a detached HMAC-SHA256 attestation stored outside checkpoint folders. The trust key is machine-local and ACL-protected; this is not an independent SB712 witness or disaster-recovery copy.
- **Node Brigades** — named software roles in the prototype; their labels do not imply independent agents, separate identities, or external certification.
- **One Control Room** — loopback-only interactive command, topology, pressure, proof, and recovery console at `http://127.0.0.1:7888/`.

## Unified JGA One-System installer (existing repositories)

See [the One-System Integration Ledger](docs/ONE_SYSTEM_INTEGRATION_LEDGER.md) for the canonical component map, trust laws, evidence boundaries, and remaining integration gates.

From the root of this existing OASIS checkout, open PowerShell 7 and run:

```powershell
Set-ExecutionPolicy -Scope Process Bypass; .\Install-JGA-OneSystem.ps1
```

This orchestrator uses the existing OASIS user installer, BCT Computer installer, developer-stack bootstrap, and IROONLINK3 verification script. It uses the existing BCT `main` checkout when present, fetches its origin, and stops rather than resetting or overwriting a checkout that differs from `origin/main`. It preserves existing OASIS/BCT install folders rather than replacing them. It runs BCT unit tests and IROONLINK3 verification before staging new installs, then writes `state/one-system-install-report.json`.

Optional switches: `-SkipDevTools`, `-SkipBCTTests`, and `-SkipIROONLINK3Tests`. Skipped tests are recorded as skipped, never passed.

**Integration boundary:** this is a unified foundation installer, not proof that every designed subsystem is complete. The AVA-to-OASIS runtime bridge/authenticated IPC, independent SB712 quorum, full Phoenix sectional recovery, OS-level resource enforcement, and target-hardware performance tests remain open gates. The installer does not install a kernel driver, change Defender policy, enable remote access, or perform destructive recovery.

## Windows development stack and install

Clone the isolated repair branch and enter the repository:

```powershell
git clone https://github.com/jgaos2026-gif/oasis.git "$HOME\JGA\oasis"
Set-Location "$HOME\JGA\oasis"
```

Install the workstation tools from a normal PowerShell session:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\tools\Install-JGADevStack.ps1
```

The bootstrap installs PowerShell 7, VS Code, Git, Python 3.14, Node.js LTS, recommended VS Code extensions, and a project-scoped Supabase CLI under `$HOME\JGA\tooling`. Close and reopen PowerShell if a newly installed command is not visible, then rerun the script. Open the workspace with `code .`; its VS Code settings select PowerShell 7 and add the local Supabase CLI to the integrated terminal PATH.

The unified user-level installer above is the recommended starting path. The elevated Pavilion installer below is a separate legacy/advanced path, not required for the first installation:

```powershell
.\Install-OASIS-Pavilion.ps1 -SkipToolInstall
```

The default OASIS install does **not** register scheduled tasks, change Defender settings, or enable System Restore. Those are explicit opt-ins:

```powershell
.\Install-OASIS-Pavilion.ps1 -SkipToolInstall -RegisterScheduledTasks
.\Install-OASIS-Pavilion.ps1 -SkipToolInstall -ApplyDefenderBaseline
.\Install-OASIS-Pavilion.ps1 -SkipToolInstall -EnableSystemRestore
```

Review scheduled-task actions before using `-RegisterScheduledTasks`. Local Supabase containers require Docker Desktop and are deliberately not started by the bootstrap.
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

Deployment installs the OASIS foundation under `C:\OASIS` by default, creates a local ledger, initializes the machine-local Phoenix trust key, and creates a locally attested checkpoint. Scheduled tasks are not registered by default. Defender and System Restore settings remain unchanged unless their explicit switches are supplied.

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

`full` restores only the OASIS foundation from a checkpoint whose certificate is verified against a detached HMAC-SHA256 attestation stored outside the checkpoint folder. The key is local to this Windows machine and protected by a file ACL. It helps detect checkpoint-folder tampering, but it is not an independent SB712 witness, does not protect against a fully privileged compromise, and is not a substitute for an offline backup. All selected sections are preflight-checked before the first live section is changed; abrupt power-loss atomicity has not yet been proven.

## Security boundary

“Offensive measures” means defensive threat hunting, containment, evidence capture, and hardening. This package does not attack other computers, persist in third-party systems, or purge evidence automatically.

Suspected drift is copied to an evidence folder and recorded in the local hash-chain ledger; the original is not isolated by this copy. Verification, validation, and certification are repeated checks in the same runtime, not independent witnesses. Microsoft Defender remains the malware authority.

## Supabase

The repository includes a Supabase migration set under `supabase/migrations/`. CI applies every migration to PostgreSQL 15, checks RLS is enabled, and verifies that the `oasis_events` table rejects UPDATE. The database hardening limits table grants to `service_role`, bounds telemetry values, and allows the client to omit the local filesystem path. Runtime status snapshots are supported; runtime event publishing to `oasis_events` is not yet wired.

Supabase CLI is installed project-scoped by `tools/Install-JGADevStack.ps1`. In the VS Code PowerShell 7 terminal:

```powershell
supabase --version
supabase --help
```

To connect a hosted project, use the project reference and credentials supplied by the project owner. Never commit `.env` files or service-role keys. Set the service-role key only in the local user environment or a secret manager:

```powershell
$env:OASIS_SUPABASE_PROJECT_REF = 'your-project-ref'
$env:OASIS_SUPABASE_SERVICE_ROLE_KEY = 'your-service-role-key'
$env:OASIS_SUPABASE_URL = 'https://your-project-ref.supabase.co'
```

The service-role key is read only from `OASIS_SUPABASE_SERVICE_ROLE_KEY`; it is not loaded from the checked-in JSON configuration. Remote URLs must use HTTPS. The client does not send the local filesystem path to Supabase.

Then verify connectivity and publish a status snapshot:

```powershell
oasisctl supabase ping
oasisctl supabase push
```

Automatic status publishing remains disabled by default. Enable it only after reviewing the data fields and hosted project policies. Local Supabase services require Docker Desktop; on an 8 GB machine, start them only after checking available memory and only when local database testing is needed.