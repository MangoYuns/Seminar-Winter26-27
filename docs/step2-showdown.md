# Step 2: Race showdown

| Program | Bug | Go `-race` (vector clocks) | Grace (HB sets) |
|---|---|---|---|
| A `races/a_basic.go` | two unsynchronized `counter++` | race, every run | write-write race |
| B `races/b_asym_chan.go` | write after `ch <- 1`, read after `<-ch` | race, every run | write-read race |
| C `races/c_safe.go` | none: token ring over 4 goroutines | clean | clean |

Go results: Linux, Go 1.24, 3 runs each. TODO: rerun on Windows with
`.\run_go_race.ps1 -Runs 20` and paste the counts here.

## How Grace was fed

`src/traces.py` replays each program as a sequence of Grace events
(`go`, `read`, `write`, `send`, `recv`). Process 0 is main.

Limitation: Grace models buffered channels only (capacity >= 1). The
unbuffered channels in C are replayed as capacity 1. A rendezvous gives
*more* ordering than a buffered channel, so if C is clean with capacity 1,
it is also clean with the real unbuffered channels.

## Why B is interesting

The send->receive edge only orders what the worker did *before* the send.
The write after the send is invisible to main's HB set:

```
[TEL] read 0 result  <-- RACE (wr)
      proc 0 |HB|=0: HB([])
      proc 1 |HB|=1: HB([('w', 1, 'result')])
```

## TODO

- Real TSan traces through `t2g.py` (Dockerfile, see setup.md).
