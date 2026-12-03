#!/bin/sh
# All programs in races/ plus the upstream example through the real pipeline
# (Go program -> patched TSan -> t2g.py -> Grace). Same as grace_go.sh on
# every file. Needs a one-time `bash setup_tsan.sh` (Linux or WSL).
cd "$(dirname "$0")"
exec bash ./grace_go.sh races/*.go src/examples/producer_consumers.go
