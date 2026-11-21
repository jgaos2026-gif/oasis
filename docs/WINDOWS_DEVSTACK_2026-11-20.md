# JGA Windows development stack

Installs PowerShell 7, VS Code, Git, Python 3.14, Node.js LTS, VS Code extensions, and a project-scoped Supabase CLI under the user's JGA workspace.

Run from a normal PowerShell terminal:

    Set-ExecutionPolicy -Scope Process Bypass
    .\tools\Install-JGADevStack.ps1

The script is re-runnable. If winget installs tools but they are not visible in the current PATH, close and reopen PowerShell and rerun.

Supabase CLI is project-scoped in `$HOME\JGA\tooling`. Invoke with:

    npx --prefix "$HOME\JGA\tooling" supabase --version

Local Supabase services require Docker Desktop. Do not start the full local stack on an 8 GB machine until memory headroom is measured. Hosted project linking and deployments require the correct project reference and credentials. Never commit `.env` or access tokens.

CI parses PowerShell, runs Pester tests, and executes PSScriptAnalyzer. Static checks do not substitute for Windows install/reboot tests, Docker tests, database migration tests, or Phoenix power-loss testing.
## Phoenix trust and recovery boundary
The installer initializes a 32-byte HMAC-SHA256 key under `%ProgramData%\JGA\OASIS\trust`, with an ACL for the installing user, SYSTEM, and local Administrators. Detached attestations are stored beside that trust directory, not inside checkpoint folders. Restore fails closed if the key or attestation is missing or if the certificate bytes change.

This is a machine-local trust anchor, **not** an independent SB712 witness quorum. A fully privileged attacker or compromise of the installing account can still alter both the trust material and checkpoints. Do not describe this as independent certification or use it as the only disaster-recovery copy.

## OASIS installer controls
The OASIS installer requires PowerShell 7 and elevation because the installation target defaults to `C:\OASIS`. Defender changes, System Restore enablement, and SYSTEM/logon scheduled tasks are now opt-in switches. They are not applied by default. The installer no longer executes an unpinned remote Scoop bootstrap. Supabase CLI is expected from the project-scoped JGA tooling bootstrap.

Examples after reviewing the task actions:
- `./Install-OASIS-Pavilion.ps1` installs core files and initializes local checkpoint trust without registering scheduled tasks or changing Defender/System Restore settings.
- Add `-RegisterScheduledTasks` only after reviewing each scheduled task action and trigger.
- Add `-ApplyDefenderBaseline` or `-EnableSystemRestore` only when you explicitly want those machine settings changed.

Supabase service-role credentials are read only from `OASIS_SUPABASE_SERVICE_ROLE_KEY`; they are not loaded from the checked-in JSON config. Use a secret store or per-user environment variable, never commit the key.
## Supabase database baseline
The Supabase migration set is applied in CI against PostgreSQL 15. The hardening migration makes `root_path` nullable so the client can stop transmitting local filesystem paths, bounds memory telemetry, restricts table grants to `service_role`, and blocks UPDATE/DELETE on `oasis_events`. CI verifies that the migrations apply, RLS is enabled, and an event update is rejected.

Hosted Supabase deployment is still a separate authenticated operation. Do not paste a service-role key into chat or commit it. Set `OASIS_SUPABASE_SERVICE_ROLE_KEY` in the local user environment or a secret manager. The project URL must be HTTPS outside localhost.
## VS Code workspace
Open the cloned OASIS folder with `code .`. The checked-in `.vscode` settings select PowerShell 7 as the integrated terminal, add the project-scoped Supabase CLI directory to the VS Code terminal PATH, and recommend the PowerShell/Python extensions. The settings are workspace-scoped; they do not change the machine-wide PATH.