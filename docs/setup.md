# Setup (Windows)

## Prerequisites

```powershell
winget install GoLang.Go               # then open a new PowerShell window
python --version                       # Python 3.8+ (winget install Python.Python.3.12 if missing)
```

`go run -race` on Windows needs cgo and a C compiler. If it says
`-race requires cgo` or `gcc not found`:

```powershell
winget install BrechtSanders.WinLibs.POSIX.UCRT    # MinGW-w64 gcc
$env:CGO_ENABLED = "1"
```

If PowerShell blocks the scripts, run them as
`powershell -ExecutionPolicy Bypass -File .\run_go_race.ps1`.

## Check the engine

```powershell
cd src
$env:GRACE_TELEMETRY = "0"; python -m unittest test_grace test_t2g; $env:GRACE_TELEMETRY = "1"
cd ..
```

Expected: `Ran 33 tests ... OK`. Set `GRACE_TELEMETRY=0` to silence the
`[TEL]` output.

## Run both detectors

```powershell
.\run_go_race.ps1 -Runs 20     # Go's vector-clock detector
.\run_grace.ps1                # Grace (HB sets) with telemetry
```

Output goes to `results\` (git-ignored).

## Real TSan traces (optional, untested)

Grace can also consume traces printed by a patched TSan (`src/t2g.py`,
`src/tsan_patch.diff`). This needs Linux, so it lives in the `Dockerfile`
(Docker Desktop with the WSL2 backend):

```powershell
docker build -t grace-lab .        # 30-90 min: compiles part of LLVM
docker run -it -v "${PWD}\races:/races" grace-lab bash
```

It pins Go 1.14 and early-2020 LLVM to match the patch. If `git apply`
fails, move the `--before=` date. If `-race` crashes, try `golang:1.13-buster`.
