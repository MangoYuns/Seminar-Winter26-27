#!/usr/bin/env bash
# Analyse real Go programs with Grace: the program is actually run, the
# patched TSan records what happens, t2g.py turns that into Grace events.
# Edit a .go file, run this again, and Grace sees the new code.
#
#   ./grace_go.sh races/b_wr.go           # one program
#   ./grace_go.sh races/*.go                     # several
#
# Needs a one-time `bash setup_tsan.sh` (Linux or WSL).
# Full logs: traces/<name>.tsan.txt (TSan) and traces/<name>.grace.txt (Grace).
set -u
REPO="$(cd "$(dirname "$0")" && pwd)"
TC="${GRACE_TOOLCHAIN:-$HOME/grace-toolchain}"
if [ ! -x "$TC/go/bin/go" ]; then
  echo "Toolchain not found in $TC. Run once: bash setup_tsan.sh"; exit 1
fi
if [ $# -eq 0 ]; then echo "usage: ./grace_go.sh <program.go> [...]"; exit 1; fi
export GOROOT="$TC/go" PATH="$TC/go/bin:$PATH" GO111MODULE=off GOFLAGS=
mkdir -p "$REPO/traces"
tmp="$(mktemp -d)"
status=0

for src in "$@"; do
  name="$(basename "$src" .go)"
  tsan="$REPO/traces/$name.tsan.txt"
  grace="$REPO/traces/$name.grace.txt"
  echo "=== $src"
  if ! go build -race -o "$tmp/$name" "$src"; then status=1; continue; fi
  "$tmp/$name" > "$tmp/$name.out" 2> "$tsan"
  go tool nm "$tmp/$name" > "$tmp/$name.nm"
  if ! (cd "$REPO/src" && GRACE_TELEMETRY=0 python3 t2g.py "$tsan") > "$grace" 2>&1; then
    echo "  t2g.py failed, see $grace"; status=1; continue
  fi
  python3 - "$tmp/$name.out" "$tsan" "$grace" "$tmp/$name.nm" <<'EOF'
import re, sys
out, tsan, grace, nm = sys.argv[1:]
syms = {}
for line in open(nm):
    f = line.split()
    if len(f) >= 3 and f[1] in "DdBb":          # global variables
        syms[int(f[0], 16)] = f[2]
def var(addr):
    return syms.get(int(addr, 16), "heap address " + addr)
prog_out = open(out).read().strip().splitlines()
print("  program output: " + (" | ".join(prog_out) if prog_out else "(none)"))
n_go = open(tsan).read().count("WARNING: DATA RACE")
print("  Go -race:       %s" % ("RACE (%d report(s))" % n_go if n_go else "no race"))
found = []
for m in re.finditer(r"Data race, ([a-z]+)-([a-z]+) \S+ (0x[0-9a-f]+)", open(grace).read()):
    item = "%s-%s on %s" % (m.group(1), m.group(2), var(m.group(3)))
    if item not in found:
        found.append(item)
if found:
    print("  Grace:          RACE: " + "; ".join(found))
else:
    print("  Grace:          no race")
EOF
done
rm -rf "$tmp"
exit $status
