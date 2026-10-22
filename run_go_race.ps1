# Step 2a: Go's native, vector-clock -race detector on Programs A-C.
# Runs each program N times and counts runs that reported a race.
# Usage (PowerShell, repo root):  .\run_go_race.ps1 -Runs 20
param([int]$Runs = 10)
$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force -Path results | Out-Null
foreach ($p in "a_basic", "b_asym_chan", "c_safe") {
    $hits = 0
    for ($i = 1; $i -le $Runs; $i++) {
        $out = & go run -race "races\$p.go" 2>&1 | Out-String
        if ($i -eq 1) { $out | Set-Content "results\go_race_$p.txt" }
        if ($out -match "WARNING: DATA RACE") { $hits++ }
    }
    "{0,-12} race reported in {1}/{2} runs" -f $p, $hits, $Runs
}
