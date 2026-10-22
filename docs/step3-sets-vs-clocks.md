# Step 3: Why HB sets can replace vector clocks

## From the paper (to fill in)

- Vector clock: per thread `C_t : Tid -> Nat`; a race is an access not
  covered by `C_t`. One clock tick summarizes *all* accesses between two
  synchronizations.
- HB set: per goroutine, the set of concrete memory events it is in
  happens-after with. Race check = membership / superset test:
  - write by p to z: the last write to z must be in `hb(p)`, and all
    reads since that write must be in `hb(p)` (`issuperset`).
  - read by p from z: the last write to z must be in `hb(p)`.
- TODO: rule names from the paper (R-Write, R-Read, R-Send, R-Rec, R-GC),
  and why set membership is sufficient.

## gc in action (from telemetry)

Rule R-GC (`Grace.gc`, run after every send/recv) drops from a process's
HB set:
- reads the variable no longer remembers (superseded by a newer write), and
- writes that are no longer the variable's latest write.

First measurement, Program C (4 goroutines, 3 rounds, 12 read+write pairs):
- no process's HB set ever held more than 2 events
- 19 gc calls removed at least one event

TODO: plot `total_hb` against `step` from `results/telemetry_C.csv`;
increase `rounds`/`n` in `traces.py` to show |HB| stays bounded.
