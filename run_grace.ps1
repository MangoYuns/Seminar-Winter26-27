# Step 2b: the HB-set engine (grace.py, with telemetry) on Programs A-C.
# Saves the full [TEL] log and one CSV per program to results\.
# Usage (PowerShell, repo root):  .\run_grace.ps1
New-Item -ItemType Directory -Force -Path results | Out-Null
Push-Location results
python ..\src\traces.py | Tee-Object -FilePath grace_log.txt
Pop-Location
