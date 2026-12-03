# Step 2: Race showdown

| Program | Bug | Go `-race` (vector clocks) | Grace, hand-written trace | Grace, real TSan trace |
|---|---|---|---|---|
| A `races/a_ww.go` | two unsynchronized `counter++` | race, 20/20 runs | write-write race | write-read + write-write on `main.counter` |
| B `races/b_wr.go` | write after `ch <- 1`, read after `<-ch` | race, 20/20 runs | write-read race | write-read on `main.result` |
| C `races/c_safe.go` | none: token ring over 4 goroutines | clean, 0/20 runs | clean | clean (201 rendezvous replayed) |
| `src/examples/producer_consumers.go` | none | clean | - | clean |

Go `-race` results: Linux, 20 runs per program, both with stock Go 1.24.7
and stock Go 1.14.15; identical counts. (Optional: rerun on Windows with
`.\run_go_race.ps1 -Runs 20`.)

The race addresses in the real traces were checked with `go tool nm`:
`0x6531c0` is `main.counter` in A and `main.result` in B.

## Two ways to feed Grace

1. **Hand-written traces** (`src/traces.py`): each program retyped as a
   short sequence of Grace events (`go`, `read`, `write`, `send`, `recv`).
   It does **not** read the `.go` files, so editing them does not change
   its result.
   Process 0 is main. Unbuffered channels are replayed as capacity 1.
2. **Real traces** (`grace_go.sh`, or `run_tsan_pipeline.sh` for all): the program runs under Go
   1.14.15 with a patched TSan that prints every call it gets from the Go
   runtime; `t2g.py` turns that into Grace events. Setup and the
   `t2g.py` change for unbuffered channels: [setup.md](setup.md).
   Raw output: `traces/<prog>.tsan.txt`, Grace output: `traces/<prog>.grace.txt`.

Limitation of both: Grace models buffered channels only. A rendezvous gives
*more* ordering than a buffered channel, so the capacity-1 replay in (1) can
only over-report, and if C is clean with capacity 1 it is clean with the
real unbuffered channels. In (2), `t2g.py` replays a rendezvous as message
plus acknowledgement, which gives the ordering in both directions.

## Why B is interesting

The send->receive edge only orders what the worker did *before* the send.
The write after the send is invisible to main's HB set:

```
[TEL] read 0 result  <-- RACE (wr)
      proc 0 |HB|=0: HB([])
      proc 1 |HB|=1: HB([('w', 1, 'result')])
```

## First observation from the real traces

With hand-written traces no HB set ever holds more than 2 events. With real
traces the HB sets hold roughly 800-850 events at the end of each run
(A: 837, B: 836, C: 849 at most), even after `gc`. Grace sees every memory
access the instrumented runtime and initialisation code make (only `sync`,
`syscall` and `fmt` frames are filtered), not just the three program
variables. This is relevant for the memory discussion in step 4.

## TODO

- Read the gc lines in `traces/c_safe.grace.txt` in detail.
