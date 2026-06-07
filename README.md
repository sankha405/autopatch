Windows Patch Orchestrator (PowerShell)

Overview
- Orchestrate patching from a Jump Server to offline Client Servers using PowerShell Remoting (WinRM).
- Supports WSUS-driven installs or Offline "push" of MSU packages from a network share.
- Automatic reboot handling, post-reboot verification, detailed logging, and HTML report generation.

Files
- `Patch-Orchestrator.ps1` : Main orchestrator run from the Jump Server.
- `Patch-Helpers.psm1` : Helper functions used by the orchestrator.
- `Generate-Report.ps1` : Compile per-server logs into an HTML report.
- `config.json.example` : Example configuration.

Quick start
1. Edit `config.json` (copy from `config.json.example`) and add your servers and settings.
2. On the jump server, open an elevated PowerShell prompt and run:

```powershell
# Import the helpers and run the orchestrator
.
\Auto_patch\Patch-Orchestrator.ps1 -ConfigPath .\Auto_patch\config.json
```

Notes
- Use domain credentials or export a PSCredential to an encrypted Clixml for unattended runs.
- If you use Offline mode, place `.msu` files in a network share accessible to the Jump Server and clients (\\share\\updates). The orchestrator will copy them to each client and run `wusa.exe`.
- If your environment uses WSUS, set `Mode` to `WSUS` in `config.json`. The orchestrator will trigger detection/installation remotely.

Safety
- Test against a single non-production server first.
- Ensure WinRM is enabled and allowed through firewalls on clients.

Next steps
- Tell me which mode you want to use (WSUS or Offline) and whether you want scheduled automatic runs; I can add a Scheduled Task manifest.
