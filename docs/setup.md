# Setup

There are two ways to run Grace. Only the first one looks at the Go code.

| | What Grace gets | Reads `races/*.go`? | Where |
|---|---|---|---|
| **`grace_go.sh`** | events recorded while the real Go program runs (patched TSan) | **yes** | Linux / WSL |
| `src/traces.py` | a hand-written list of events per program A-C, with telemetry | **no**, fixed copy | Windows or Linux |

Use `grace_go.sh` to check a program, and after every change to a `.go`
file. Use `traces.py` only to explain how Grace works step by step: its
`[TEL]` output is short and readable, but it always shows the same result,
whatever is in `races/`.

## 1. Grace on the real Go programs (WSL)

### One-time setup

In PowerShell as administrator, if WSL is not installed yet:

```powershell
wsl --install          # installs Ubuntu; restart Windows when asked
```

Then open **Ubuntu** from the start menu and run:

```sh
cd /mnt/c/Users/youne/Documents/Seminar/Seminar-Winter26-27
bash setup_tsan.sh
```

This installs `git gcc python3 golang-go` with apt if needed (asks for the
Ubuntu password), builds Go 1.14.15 and the patched TSan into
`~/grace-toolchain`, and ends with a smoke test on Program B. About
3-15 minutes depending on the machine. Running it again skips what is built.

### Every time

```sh
cd /mnt/c/Users/youne/Documents/Seminar/Seminar-Winter26-27
./grace_go.sh races/b_wr.go     # one program
./grace_go.sh races/*.go               # all of them
```

Output per program:

```
=== races/b_wr.go
  program output: result = 42
  Go -race:       RACE (1 report(s))
  Grace:          RACE: write-read on main.result
```

- `Go -race`: Go's own detector (vector clocks), from the same run.
- `Grace`: race type and the variable it happened on. Addresses of global
  variables are turned into names with `go tool nm`.
- Full logs: `traces/<name>.tsan.txt` (everything TSan printed) and
  `traces/<name>.grace.txt` (Grace's output).

Edit the `.go` file in any editor on Windows, save, run `grace_go.sh` again.

### Results (tested, 40 runs each, same verdict every run)

| Program | Go `-race` | Grace |
|---|---|---|
| `a_ww.go` | race | write-read + write-write on `main.counter` |
| `b_wr.go` | race | write-read on `main.result` |
| `c_safe.go` | no race | no race |

## 2. Hand-written replay with telemetry (Windows)

```powershell
cd src
$env:GRACE_TELEMETRY = "0"; python -m unittest test_grace test_t2g; $env:GRACE_TELEMETRY = "1"
python traces.py B            # or A, C, or nothing for all three
```

Expected for the tests: `Ran 33 tests ... OK`. `traces.py` prints a note
that it does not read the `.go` files. To change what it replays, edit the
functions `program_a/b/c` in `src/traces.py` itself.

Go's own detector on Windows:

```powershell
.\run_go_race.ps1 -Runs 20
```

It needs cgo and a C compiler. If it says `-race requires cgo` or
`gcc not found`: `winget install BrechtSanders.WinLibs.POSIX.UCRT` and
`$env:CGO_ENABLED = "1"`. If PowerShell blocks the scripts:
`powershell -ExecutionPolicy Bypass -File .\run_go_race.ps1`.

## Technical details of the pipeline

### Versions

| Piece | Version | Why this one |
|---|---|---|
| Go | 1.14.15 | Go 1.16+ uses `__tsan_release_acquire` for channels, which `t2g.py` does not parse |
| compiler-rt | llvm-project `080d046c91d2` (2020-03-24) | base of the patch (`tsan_go.cpp` blob `f5998c0c7`); the next commit to that file is Fava's own `releaseAcquire()` fix |
| C compiler | gcc (buildgo.sh default) | |

`setup_tsan.sh` does exactly this; the steps are commented there.

### Docker (alternative to WSL, not tested)

```powershell
docker build -t grace-lab .
docker run --rm -v "${PWD}:/grace" grace-lab bash /grace/run_tsan_pipeline.sh
```

### Pitfalls found on the way

- **CRLF:** `git apply` rejects `tsan_patch.diff` with Windows line endings.
  `setup_tsan.sh` converts it; `.gitattributes` keeps `*.diff` and `*.sh` LF.
- **Wrong LLVM commit:** Go 1.14.15's stock runtime was built from
  `0fb8a535` (2020-04-02), but the patch does not apply there.
- **Unbuffered channels:** upstream `t2g.py` crashes on them with
  `KeyError: ('send', 'release')`. See below.

### Change to t2g.py: unbuffered channels

For an unbuffered channel, Go 1.14's runtime calls `racesync()`, which
shows up as four lines on the channel address, spread over the two
goroutines:

```
__tsan_release,...,tid=1,0x00c00008a070   # sender
__tsan_acquire,...,tid=7,0x00c00008a070   # receiver
__tsan_release,...,tid=7,0x00c00008a070   # receiver
__tsan_acquire,...,tid=1,0x00c00008a070   # sender
```

With several goroutines running, lines of other goroutines can appear in
between, so `t2g.py` looks for the next three acquire/release lines on the
same address (the channel lock keeps other operations on that channel out).
Upstream `t2g.py` only knows the buffered pattern, and Grace only models
buffered channels. The patched `t2g.py` replays the rendezvous as two
capacity-1 channels: a send/recv on `A` (receiver learns the sender's HB
set) and a send/recv on `A_ack` (sender learns the receiver's). That gives
both directions of the Go memory model rule for unbuffered channels.
`GRACE_RENDEZVOUS=0` switches back to upstream behaviour.

A first version (2026-11-18) only matched four *consecutive* lines and
failed in some runs of the 4-goroutine programs (C); fixed on
2026-11-23 and checked with 40 runs per program.
