param(
    [string]$Liberty = ""
)

Set-Location (Join-Path $PSScriptRoot "..")
New-Item -ItemType Directory -Force -Path reports | Out-Null

if (-not (Get-Command yosys -ErrorAction SilentlyContinue)) {
    Write-Host "yosys was not found on PATH. No synthesis was run and no reports were produced."
    exit 2
}

if ($Liberty -ne "") {
    $env:LIBERTY = (Resolve-Path $Liberty).Path
}

foreach ($cfg in @(@(0, 0), @(1, 0), @(1, 1))) {
    $env:LOW_POWER = "$($cfg[0])"
    $env:BPRED = "$($cfg[1])"
    yosys -q -c synthesis/synth_yosys.tcl
    if ($LASTEXITCODE -ne 0) {
        Write-Host "yosys failed for LOW_POWER=$($cfg[0]) BPRED=$($cfg[1])"
        exit 1
    }
}

if (($Liberty -ne "") -and (Get-Command sta -ErrorAction SilentlyContinue)) {
    foreach ($tag in "baseline", "low_power", "upgraded") {
        $env:TAG = $tag
        sta -no_splash -exit synthesis/sta_opensta.tcl
    }
} else {
    Write-Host "OpenSTA step skipped: needs the sta executable and a Liberty file."
}

Write-Host "Synthesis finished. Reports are in the reports folder."
exit 0
