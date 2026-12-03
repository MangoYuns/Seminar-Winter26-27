# T4: Vector Clocks vs. HB Sets, inside the Grace engine

Seminar on deadlock and data-race prediction, topic T4.
Repository: a clone of [dfava/grace](https://github.com/dfava/grace) with
telemetry added to `src/grace.py`, a set of test programs, and a working
patched-TSan pipeline (Go 1.14.15) with unbuffered-channel support in `t2g.py`.

**Grace on the real Go programs:** `./grace_go.sh races/<prog>.go` in WSL
(one-time `bash setup_tsan.sh`), see [setup.md](setup.md). `src/traces.py`
is a hand-written replay and does not read the `.go` files.

| Step | What | Status | Notes |
|---|---|---|---|
| 1 | Deploy Grace and add telemetry to write/read/send/recv (+ gc) | done | [setup.md](setup.md), [step1-telemetry.md](step1-telemetry.md) |
| 2 | Race showdown: Programs A-C, Go `-race` vs. Grace | done: hand-written and real TSan traces, Go `-race` 20 runs | [step2-showdown.md](step2-showdown.md) |
| 3 | Paper: why HB sets can replace vector clocks; gc in action | open | [step3-sets-vs-clocks.md](step3-sets-vs-clocks.md) |
| 4 | Evaluation: why are HB sets overlooked; performance | open | [step4-evaluation.md](step4-evaluation.md) |

Paper: D. Fava, M. Steffen, *Ready, set, Go! Data-race detection and the
Go language*, SBMF 2019, [arXiv:1910.12643](https://arxiv.org/abs/1910.12643).
