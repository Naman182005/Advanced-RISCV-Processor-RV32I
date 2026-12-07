Set-Location (Join-Path $PSScriptRoot "..")
$logs = Get-ChildItem sim -Filter *.log | Sort-Object Name
$out = New-Object System.Collections.Generic.List[string]
$out.Add("# Regression summary")
$out.Add("")
$out.Add("Generated from the log files in sim.")
$out.Add("")
$out.Add("| Suite | Result | Summary line |")
$out.Add("|---|---|---|")
foreach ($log in $logs) {
    $text = Get-Content $log.FullName
    $result = ($text | Select-String "RESULT:" | Select-Object -Last 1).Line
    $summary = ($text | Select-String "^\[tb_" | Select-Object -Last 1).Line
    $out.Add("| $($log.BaseName) | $result | $summary |")
}
$out.Add("")
$out.Add("## Performance statistics")
$out.Add("")
foreach ($log in Get-ChildItem sim -Filter "tb_riscv_core_low_power.log") {
    Get-Content $log.FullName | Select-String "^PERF" | ForEach-Object { $out.Add("- " + $_.Line) }
}
$out.Add("")
$out.Add("## Switching activity, baseline versus low power")
$out.Add("")
foreach ($log in Get-ChildItem sim -Filter "tb_low_power_activity.log") {
    Get-Content $log.FullName | Select-String "^ACTIVITY" | ForEach-Object { $out.Add("- " + $_.Line) }
}
New-Item -ItemType Directory -Force -Path reports | Out-Null
$out | Set-Content reports/regression_summary.md
Write-Host "Wrote reports/regression_summary.md"
