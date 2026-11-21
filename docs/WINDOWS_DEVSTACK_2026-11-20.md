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