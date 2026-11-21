# JGA Windows development stack

Installs PowerShell 7, VS Code, Git, Python 3.14, Node.js LTS, VS Code extensions, and a project-scoped Supabase CLI under the user's JGA workspace.

Run from a normal PowerShell terminal:

    Set-ExecutionPolicy -Scope Process Bypass
    .\tools\Install-JGADevStack.ps1

The script is re-runnable. If winget installs tools but they are not visible in the current PATH, close and reopen PowerShell and rerun.

Supabase CLI is project-scoped in `$HOME\JGA\tooling`. Invoke with:

    npx --prefix "$HOME\JGA\tooling" supabase --version

Local Supabase services require Docker Desktop. Do not start the full local stack on an 8 GB machine until memory headroom is measured. Hosted project linking and deployments require the correct project reference and credentials. Never commit `.env` or access tokens.

After the development tools are installed, the recommended OASIS foundation installer is the non-elevated user-level script:\n\n    .\\Install-OASIS-User.ps1\n\nIt installs under `$HOME\\JGA\\OASIS`, refuses to overwrite a non-empty target, and does not register tasks, change Defender/System Restore, or write machine-wide environment settings. The older `Install-OASIS-Pavilion.ps1` remains a legacy elevated installer and is not the recommended first-install path. Do not run it until its privileged actions have been separately reviewed.\n\nCI parses PowerShell, runs Pester tests, executes PSScriptAnalyzer, and performs an isolated Windows install/restore smoke test using the user-level installer. This does not substitute for tests on the Pavilion, reboot/power-loss tests, Docker tests, or independent SB712 witness certification.
## Phoenix trust and recovery boundary
The user-level installer stores a 32-byte HMAC-SHA256 key under the user's OASIS install tree at `state\\trust\\phoenix.key`; detached attestations are stored under the same trust directory, outside checkpoint folders. Restore fails closed if the key or attestation is missing or if certificate bytes change.

This is a user-local integrity check, **not** an independent SB712 witness quorum. A compromise of the same user account can alter both trust material and checkpoints. Do not describe this as independent certification or use it as the only disaster-recovery copy.

## Supabase database baseline
The Supabase migration set is applied in CI against PostgreSQL 15. The hardening migration makes `root_path` nullable so the client can stop transmitting local filesystem paths, bounds memory telemetry, restricts table grants to `service_role`, and blocks UPDATE/DELETE on `oasis_events`. CI verifies that the migrations apply, RLS is enabled, and an event update is rejected.

Hosted Supabase deployment is still a separate authenticated operation. Do not paste a service-role key into chat or commit it. Set `OASIS_SUPABASE_SERVICE_ROLE_KEY` in the local user environment or a secret manager. The project URL must be HTTPS outside localhost.
## VS Code workspace
Open the cloned OASIS folder with `code .`. The checked-in `.vscode` settings select PowerShell 7 as the integrated terminal, add the project-scoped Supabase CLI directory to the VS Code terminal PATH, and recommend the PowerShell/Python extensions. The settings are workspace-scoped; they do not change the machine-wide PATH.