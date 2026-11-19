#!/bin/sh
# Real TSan traces -> Grace for every program in races/ (plus the upstream
# example). Needs Linux and Go 1.14 with the patched race_linux_amd64.syso,
# i.e. run it inside the grace-lab Docker image (see docs/setup.md):
#
#   docker run --rm -v "${PWD}:/grace" grace-lab sh /grace/run_tsan_pipeline.sh
#
# Writes traces/<prog>.tsan.txt (raw patched-TSan output, including Go's own
# race report) and traces/<prog>.grace.txt (t2g.py + grace.py output).
cd "$(dirname "$0")"
mkdir -p traces
for f in races/*.go src/examples/producer_consumers.go; do
  p=$(basename "$f" .go)
  go run -race "$f" > "traces/$p.out" 2> "traces/$p.tsan.txt"
  GRACE_TELEMETRY=0 python3 src/t2g.py "traces/$p.tsan.txt" > "traces/$p.grace.txt" 2>&1 \
    || echo "  t2g.py failed on $p, see traces/$p.grace.txt"
  printf "%-20s go -race: %s race report(s)   grace: %s race report(s)\n" "$p" \
    "$(grep -c 'WARNING: DATA RACE' "traces/$p.tsan.txt")" \
    "$(grep -c 'Data race' "traces/$p.grace.txt")"
done
