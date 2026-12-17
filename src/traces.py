"""Hand-written Grace traces that mirror races/a_basic.go, b_asym_chan.go
and c_safe.go, so the telemetered engine (grace.py) runs right away,
without the patched-TSan pipeline.

IMPORTANT: this file does NOT read the .go files. Each program is retyped
here as a fixed list of events, so editing races/*.go changes nothing here.
To analyse the real Go programs use ../grace_go.sh (see README.md).

    python traces.py          # run all three
    python traces.py A        # run just one (A, B or C)

Process 0 is main. Grace models only buffered channels (capacity >= 1),
so the unbuffered channels in the Go programs are replayed as capacity 1.
That gives fewer happens-before edges than a real rendezvous, so a
"no race" verdict for C still holds.
"""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from grace import Grace, DataRace

def new():
    g = Grace(verbose=False)   # [TEL] lines come from the telemetry in grace.py
    g.initProc(0)
    return g

def races(results):
    return [r for r in results if isinstance(r, DataRace)]

def program_a():
    """Two unsynchronized writes to counter."""
    g = new()
    g.mkchan("done", 1)
    out = []
    g.go(0, 1)
    out.append(g.write(1, "counter"))   # goroutine: counter++
    out.append(g.write(0, "counter"))   # main: counter++  -> write-write race
    return g, races(out)

def program_b():
    """Write after send, read after receive (buffered channel)."""
    g = new()
    g.mkchan("ch", 1)
    out = []
    g.go(0, 1)
    g.send(1, "ch")                     # worker: ch <- 1
    out.append(g.write(1, "result"))    # worker: result = 42 (after the send)
    g.recv(0, "ch")                     # main: <-ch
    out.append(g.read(0, "result"))     # main reads -> write-read race
    return g, races(out)

def program_c(n=4, rounds=3):
    """Token ring (unbuffered in Go, capacity 1 here): race-free."""
    g = new()
    for i in range(n):
        g.mkchan(f"ring{i}", 1)
    g.mkchan("done", 1)
    for i in range(1, n + 1):
        g.go(0, i)                      # goroutine i owns ring[i-1]
    out = []
    g.send(0, "ring0"); g.recv(1, "ring0")       # main starts the token
    for r in range(rounds):
        for i in range(n):
            pid = i + 1
            out.append(g.read(pid, "shared"))
            out.append(g.write(pid, "shared"))   # shared += id
            if i == n - 1 and r == rounds - 1:
                g.send(pid, "done"); g.recv(0, "done")
            else:
                nxt = (i + 1) % n
                g.send(pid, f"ring{nxt}"); g.recv(nxt + 1, f"ring{nxt}")
    out.append(g.read(0, "shared"))              # main prints shared
    return g, races(out)

PROGRAMS = {"A": program_a, "B": program_b, "C": program_c}

if __name__ == "__main__":
    print("NOTE: hand-written replay of programs A-C; it does not read races/*.go.")
    print("      For the real Go programs use grace_go.sh (README.md).")
    picks = [a.upper() for a in sys.argv[1:]] or list(PROGRAMS)
    summary = []
    for p in picks:
        print(f"\n===================== Program {p} =====================")
        g, found = PROGRAMS[p]()
        g.save_telemetry(f"telemetry_{p}.csv")
        print(f"[TEL] wrote {len(g.tel_rows)} rows to telemetry_{p}.csv")
        summary.append((p, len(found), [r.drType for r in found]))
    print("\nSummary (Grace):")
    for p, n, kinds in summary:
        print(f"  Program {p}: {n} race(s) {kinds}")
