function Write-ServerLog {
    param(
        [string]$LogRoot,
        [string]$Server,
        [string]$Message
    )
    $ts = (Get-Date).ToString('yyyyMMdd_HHmmss')
    $dir = Join-Path -Path $LogRoot -ChildPath $Server
    if (-not (Test-Path $dir)) { New-Item -Path $dir -ItemType Directory | Out-Null }
    $file = Join-Path $dir "patch.log"
    $line = "[$((Get-Date).ToString('s'))] $Message"
    Add-Content -Path $file -Value $line
}

function Test-RemoteAvailable {
    param([string]$ComputerName, [System.Management.Automation.PSCredential]$Credential)
    try {
        Test-WSMan -ComputerName $ComputerName -ErrorAction Stop -Credential $Credential | Out-Null
        return $true
    } catch { return $false }
}

function Copy-FilesToRemote {
    param(
        [string]$ComputerName,
        [System.Management.Automation.PSCredential]$Credential,
        [string]$LocalPath,
        [string]$RemotePath
    )
    $s = New-PSSession -ComputerName $ComputerName -Credential $Credential -ErrorAction Stop
    Invoke-Command -Session $s -ScriptBlock { param($p) if (-not (Test-Path $p)) { New-Item -Path $p -ItemType Directory | Out-Null } } -ArgumentList $RemotePath
    Copy-Item -Path (Join-Path $LocalPath '*') -Destination $RemotePath -ToSession $s -Recurse -Force
    Remove-PSSession $s
}

function Install-MSU-Remote {
    param(
        [string]$ComputerName,
        [System.Management.Automation.PSCredential]$Credential,
        [string[]]$MsuPaths
    )
    $sb = {
        param($msus)
        $results = @()
        foreach ($m in $msus) {
            $r = @{File=$m; Success=$false; Output=$null}
            try {
                Start-Process -FilePath 'wusa.exe' -ArgumentList "$m","/quiet","/norestart" -Wait -NoNewWindow -ErrorAction Stop
                $r.Success = $true
            } catch { $r.Output = $_.ToString() }
            $results += $r
        }
        return $results
    }
    Invoke-Command -ComputerName $ComputerName -Credential $Credential -ScriptBlock $sb -ArgumentList ($MsuPaths) -ErrorAction Stop
}

function Trigger-WindowsUpdateInstall-Remote {
    param([string]$ComputerName, [System.Management.Automation.PSCredential]$Credential)
    $sb = {
        $Session = New-Object -ComObject Microsoft.Update.Session
        $Searcher = $Session.CreateUpdateSearcher()
        $SearchResult = $Searcher.Search("IsInstalled=0 and IsHidden=0")
        $toInstall = New-Object -ComObject Microsoft.Update.UpdateColl
        foreach ($u in $SearchResult.Updates) { $toInstall.Add($u) | Out-Null }
        if ($toInstall.Count -eq 0) { return @{Status='NoUpdates'; Count=0} }
        $Downloader = $Session.CreateUpdateDownloader(); $Downloader.Updates = $toInstall; $Downloader.Download()
        $Installer = $Session.CreateUpdateInstaller(); $Installer.Updates = $toInstall; $res = $Installer.Install()
        return @{Status='Installed'; RebootRequired = [bool]$res.RebootRequired; ResultCode = $res.ResultCode}
    }
    Invoke-Command -ComputerName $ComputerName -Credential $Credential -ScriptBlock $sb -ErrorAction Stop
}

function Get-PendingReboot-Remote {
    param([string]$ComputerName, [System.Management.Automation.PSCredential]$Credential)
    $sb = {
        $keys = @(
            'HKLM:\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Component Based Servicing\\RebootPending',
            'HKLM:\SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\WindowsUpdate\\Auto Update\\RebootRequired',
            'HKLM:\SYSTEM\\CurrentControlSet\\Control\\Session Manager\\PendingFileRenameOperations'
        )
        foreach ($k in $keys) { if (Test-Path $k) { return $true } }
        return $false
    }
    Invoke-Command -ComputerName $ComputerName -Credential $Credential -ScriptBlock $sb -ErrorAction Stop
}

function Wait-For-RemoteReady {
    param([string]$ComputerName, [int]$TimeoutSeconds = 600, [System.Management.Automation.PSCredential]$Credential)
    $start = Get-Date
    while (((Get-Date) - $start).TotalSeconds -lt $TimeoutSeconds) {
        if (Test-RemoteAvailable -ComputerName $ComputerName -Credential $Credential) { return $true }
        Start-Sleep -Seconds 10
    }
    return $false
}

function Get-InstalledHotFixes-Remote {
    param([string]$ComputerName, [System.Management.Automation.PSCredential]$Credential)
    Invoke-Command -ComputerName $ComputerName -Credential $Credential -ScriptBlock { Get-HotFix | Select-Object Source, Description, HotFixID, InstalledOn } -ErrorAction Stop
}

Export-ModuleMember -Function *
