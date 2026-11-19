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

## Run both detectors (hand-written traces)

```powershell
.\run_go_race.ps1 -Runs 20     # Go's vector-clock detector
.\run_grace.ps1                # Grace (HB sets) with telemetry, on src/traces.py
```

Output goes to `results\` (git-ignored).

## Real TSan traces (tested on Linux, 2026-11-18)

Grace can also consume what a patched TSan prints while the Go program runs
(`src/tsan_patch.diff` + `src/t2g.py`). The results of the tested run are
committed in `traces/` (see [step2-showdown.md](step2-showdown.md)).

### What worked, exactly

| Piece | Version | Why this one |
|---|---|---|
| Go | 1.14.15 | Go 1.16+ uses `__tsan_release_acquire` for channels, which `t2g.py` does not parse |
| compiler-rt | llvm-project `080d046c91d2` (2020-03-24) | base of the patch (`tsan_go.cpp` blob `f5998c0c7`); the next commit to that file is Fava's own `releaseAcquire()` fix |
| C compiler | gcc (buildgo.sh default) | |

Steps (Linux shell):

```sh
# 1. Go 1.14.15 (here built from source; any Go >= 1.4 works as bootstrap)
git clone --depth 1 --branch go1.14.15 https://github.com/golang/go.git go1.14
(cd go1.14/src && GOROOT_BOOTSTRAP=$(go env GOROOT) ./make.bash)
export PATH=$PWD/go1.14/bin:$PATH GO111MODULE=off

# 2. compiler-rt at the patch base, patched
git clone --filter=blob:none --no-checkout https://github.com/llvm/llvm-project.git llvm
(cd llvm && git checkout 080d046c91d26bd3b0afba817cf5c2f99d1288ff -- compiler-rt)
sed 's/\r$//' src/tsan_patch.diff > /tmp/tsan.diff     # CRLF from a Windows checkout breaks git apply
(cd llvm && git apply --directory=compiler-rt /tmp/tsan.diff)

# 3. build the race runtime (a few minutes) and swap it into Go
(cd llvm/compiler-rt/lib/tsan/go && ./buildgo.sh)
R=$(go env GOROOT)/src/runtime/race
cp $R/race_linux_amd64.syso $R/race_linux_amd64.syso.orig
cp llvm/compiler-rt/lib/tsan/go/race_linux_amd64.syso $R/

# 4. run everything
sh run_tsan_pipeline.sh
```

### Same thing in Docker (Windows)

The `Dockerfile` does steps 2-3 on top of the `golang:1.14-buster` image
(Docker Desktop with the WSL2 backend). The Docker build itself has not been
run yet; it uses the same versions as above.

```powershell
docker build -t grace-lab .
docker run --rm -v "${PWD}:/grace" grace-lab sh /grace/run_tsan_pipeline.sh
```

### Pitfalls found on the way

- **CRLF:** `git apply` rejects `tsan_patch.diff` with Windows line endings
  ("patch does not apply"). `.gitattributes` now keeps `*.diff` and `*.sh` LF.
- **Wrong LLVM commit:** Go 1.14.15's stock runtime was built from
  `0fb8a535` (2020-04-02), but the patch does not apply there: Fava's
  `releaseAcquire()` commit already changed `tsan_go.cpp`. Use `080d046c`.
- **Unbuffered channels:** upstream `t2g.py` crashes on them with
  `KeyError: ('send', 'release')`. See below.

### Change to t2g.py: unbuffered channels

For an unbuffered channel, Go 1.14's runtime calls `racesync()`, which shows
up as four consecutive lines on the channel address, spread over the two
goroutines:

```
__tsan_release,...,tid=1,0x00c00008a070   # sender
__tsan_acquire,...,tid=7,0x00c00008a070   # receiver
__tsan_release,...,tid=7,0x00c00008a070   # receiver
__tsan_acquire,...,tid=1,0x00c00008a070   # sender
```

Upstream `t2g.py` only knows the buffered pattern (acquire then release by
the same goroutine), and Grace only models buffered channels. The patched
`t2g.py` recognises the four lines and replays the rendezvous as two
capacity-1 channels: a send/recv on `A` (receiver learns the sender's HB
set) and a send/recv on `A_ack` (sender learns the receiver's). That gives
both directions of the Go memory model rule for unbuffered channels.
`GRACE_RENDEZVOUS=0` switches back to upstream behaviour.
