param(
    [string]$LogRoot = './logs',
    [string]$OutPath = './logs/report.html'
)

if (-not (Test-Path $LogRoot)) { Write-Error "Log root not found: $LogRoot"; exit 1 }

$servers = Get-ChildItem -Path $LogRoot -Directory
$rows = @()
foreach ($s in $servers) {
    $hotfixFile = Join-Path $s.FullName 'hotfixes.json'
    $wuFile = Join-Path $s.FullName 'wu_result.json'
    $installFile = Join-Path $s.FullName 'install_result.json'
    $logText = Get-Content -Path (Join-Path $s.FullName 'patch.log') -ErrorAction SilentlyContinue | Out-String
    $hotfixes = if (Test-Path $hotfixFile) { (Get-Content $hotfixFile -Raw | ConvertFrom-Json) } else { @() }
    $wu = if (Test-Path $wuFile) { (Get-Content $wuFile -Raw | ConvertFrom-Json) } else { $null }
    $install = if (Test-Path $installFile) { (Get-Content $installFile -Raw | ConvertFrom-Json) } else { $null }
    $rows += [PSCustomObject]@{
        Server = $s.Name
        UpdateCount = ($hotfixes | Measure-Object).Count
        WSUSResult = if ($wu) { $wu.Status } else { $null }
        InstallResult = if ($install) { 'See install_result.json' } else { $null }
        Log = $logText
    }
}

$html = "<html><head><title>Patching Report</title><style>body{font-family:Segoe UI,Arial;}table{border-collapse:collapse;}td,th{border:1px solid #ddd;padding:6px}</style></head><body>"
$html += "<h2>Patching report generated: $((Get-Date).ToString())</h2>"
$html += "<table><tr><th>Server</th><th>Installed updates</th><th>WSUS/Install status</th></tr>"
foreach ($r in $rows) {
    $html += "<tr><td>$($r.Server)</td><td>$($r.UpdateCount)</td><td>$($r.WSUSResult) $($r.InstallResult)</td></tr>"
}
$html += "</table><hr/>"
foreach ($r in $rows) {
    $html += "<h3>$($r.Server)</h3><pre>$([System.Web.HttpUtility]::HtmlEncode($r.Log))</pre>"
}
$html += "</body></html>"

Set-Content -Path $OutPath -Value $html -Encoding UTF8
Write-Host "Report written to: $OutPath"
