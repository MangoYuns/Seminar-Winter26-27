# Step 1: Telemetry in grace.py

Changes are confined to `src/grace.py` (see `git diff src/grace.py`).

## Where the logic lives

- `HB`, `Var`, `Proc`, `Chan` are state containers:
  - `Proc.hb`: the HB set of a goroutine, i.e. the memory events it "knows about".
  - `Var`: the last write `m` to a variable plus the reads since then (`rds`).
  - `Chan`: a forward queue `fq` (HB sets carried by sent messages) and a
    backward queue `bq` (HB sets that receivers hand back to later senders).
- The rules are methods of `Grace`: `write`, `read`, `send`, `recv`,
  `go`, `close`, `gc`.

## What was added

- `TELEMETRY` switch (env var `GRACE_TELEMETRY`, default on).
- `Grace._tel(op, ...)`: after each rule, prints every process's HB set with
  its size, every variable and every channel queue, and records a row
  (step, op, race, total |HB|, |HB| per process).
- Hooks in `write`/`read` (success and race paths), `send`/`recv` (also
  prints the HB set the process *learns* from the channel), and `gc`
  (|HB| before -> after per process).
- `Grace.save_telemetry(path)`: writes the rows to CSV.

## Example output (Program A)

```
[TEL] write 0 counter  <-- RACE (ww)
      proc 0 |HB|=1: HB([('w', 0, 'counter')])
      proc 1 |HB|=1: HB([('w', 1, 'counter')])
      var  counter, 1, HB([])
```

Goroutine 1's latest write to `counter` has label 1. Main's HB set only
contains the initial write (label 0), so main does not know about write 1.
That makes main's write a write-write race.
