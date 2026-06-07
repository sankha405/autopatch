param(
    [string]$ConfigPath = "./config.json"
)

Import-Module -Name "${PSScriptRoot}\Patch-Helpers.psm1" -Force

if (-not (Test-Path $ConfigPath)) { Write-Error "Config file not found: $ConfigPath"; exit 1 }
$config = Get-Content $ConfigPath -Raw | ConvertFrom-Json

$logRoot = if ($config.LogRoot) { Resolve-Path -Path $config.LogRoot -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Path } else { Join-Path $PSScriptRoot 'logs' }
if (-not (Test-Path $logRoot)) { New-Item -Path $logRoot -ItemType Directory | Out-Null }

# Credential
if ($config.CredentialFile -and (Test-Path $config.CredentialFile)) {
    $Credential = Import-Clixml -Path $config.CredentialFile
} else {
    $Credential = Get-Credential -Message "Credential to use for remoting to clients"
}

foreach ($server in $config.Servers) {
    Write-Host "--- Processing $server ---"
    Write-ServerLog -LogRoot $logRoot -Server $server -Message "Starting patch run"
    try {
        if (-not (Test-RemoteAvailable -ComputerName $server -Credential $Credential)) {
            Write-ServerLog -LogRoot $logRoot -Server $server -Message "WinRM not available"
            continue
        }

        $serverLog = Join-Path $logRoot $server
        if (-not (Test-Path $serverLog)) { New-Item -Path $serverLog -ItemType Directory | Out-Null }

        if ($config.Mode -eq 'Offline') {
            Write-ServerLog -LogRoot $logRoot -Server $server -Message "Mode=Offline: copying packages"
            $remoteTemp = $config.RemoteTempPath
            Copy-FilesToRemote -ComputerName $server -Credential $Credential -LocalPath $config.OfflineShare -RemotePath $remoteTemp
            $msuFiles = Invoke-Command -ComputerName $server -Credential $Credential -ScriptBlock { param($p) Get-ChildItem -Path $p -Filter '*.msu' -File | ForEach-Object { $_.FullName } } -ArgumentList $remoteTemp
            if ($msuFiles.Count -eq 0) { Write-ServerLog -LogRoot $logRoot -Server $server -Message "No MSU files found on remote." }
            else {
                Write-ServerLog -LogRoot $logRoot -Server $server -Message "Installing $($msuFiles.Count) MSU(s)"
                $res = Install-MSU-Remote -ComputerName $server -Credential $Credential -MsuPaths $msuFiles
                $res | ConvertTo-Json | Out-File -FilePath (Join-Path $serverLog 'install_result.json') -Encoding UTF8
            }
        } else {
            Write-ServerLog -LogRoot $logRoot -Server $server -Message "Mode=WSUS: triggering remote Windows Update"
            $res = Trigger-WindowsUpdateInstall-Remote -ComputerName $server -Credential $Credential
            $res | ConvertTo-Json | Out-File -FilePath (Join-Path $serverLog 'wu_result.json') -Encoding UTF8
        }

        # Check pending reboot
        $pending = Get-PendingReboot-Remote -ComputerName $server -Credential $Credential
        Write-ServerLog -LogRoot $logRoot -Server $server -Message "PendingReboot=$pending"
        if ($pending -and $config.AutoReboot) {
            Write-ServerLog -LogRoot $logRoot -Server $server -Message "Rebooting remote host"
            Invoke-Command -ComputerName $server -Credential $Credential -ScriptBlock { Restart-Computer -Force }

            # wait for machine to become available
            $up = Wait-For-RemoteReady -ComputerName $server -TimeoutSeconds 900 -Credential $Credential
            if (-not $up) { Write-ServerLog -LogRoot $logRoot -Server $server -Message "Timeout waiting for reboot" }
            else { Write-ServerLog -LogRoot $logRoot -Server $server -Message "Remote host reachable after reboot" }
        }

        # Verification
        $hf = Get-InstalledHotFixes-Remote -ComputerName $server -Credential $Credential
        $hf | ConvertTo-Json -Depth 3 | Out-File -FilePath (Join-Path $serverLog 'hotfixes.json') -Encoding UTF8
        Write-ServerLog -LogRoot $logRoot -Server $server -Message "Collected installed hotfixes"

    } catch {
        Write-ServerLog -LogRoot $logRoot -Server $server -Message "Error: $($_.Exception.Message)"
    }
}

# Generate report
Write-Host "Generating consolidated report..."
& "${PSScriptRoot}\Generate-Report.ps1" -LogRoot $logRoot -OutPath ($config.ReportPath)
Write-Host "Done. Report at: $($config.ReportPath)"
