# Step 2b: the HB-set engine (grace.py, with telemetry) on Programs A-C.
# NOTE: uses the hand-written replay in src/traces.py, which does NOT read
# races/*.go. For the real Go programs use grace_go.sh in WSL (docs/setup.md).
# Saves the full [TEL] log and one CSV per program to results\.
# Usage (PowerShell, repo root):  .\run_grace.ps1
New-Item -ItemType Directory -Force -Path results | Out-Null
Push-Location results
python ..\src\traces.py | Tee-Object -FilePath grace_log.txt
Pop-Location
