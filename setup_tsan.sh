#!/usr/bin/env bash
# One-time setup: builds Go 1.14.15 and the patched TSan race runtime that
# prints every event Grace needs. Linux or WSL (Ubuntu on Windows).
# Takes about 10-15 minutes. Afterwards use ./grace_go.sh <program.go>.
#
#   bash setup_tsan.sh
#
# Everything goes to ~/grace-toolchain (override with GRACE_TOOLCHAIN).
set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
TC="${GRACE_TOOLCHAIN:-$HOME/grace-toolchain}"
LLVM_COMMIT=080d046c91d26bd3b0afba817cf5c2f99d1288ff   # base of src/tsan_patch.diff
mkdir -p "$TC"
cd "$TC"

# 0. Tools. Any Go >= 1.4 works to bootstrap Go 1.14.
# build-essential brings gcc, g++ and the C headers (libc6-dev); cgo and
# buildgo.sh need all three, a bare `gcc` is not enough.
missing=""
for t in git gcc g++ python3 go; do command -v "$t" >/dev/null 2>&1 || missing="$missing $t"; done
[ -f /usr/include/stdlib.h ] || missing="$missing libc6-dev"
if [ -n "$missing" ]; then
  echo ">> missing:$missing -> installing with apt (asks for your password)"
  sudo apt-get update
  sudo apt-get install -y git build-essential python3 golang-go
fi

# 1. Go 1.14.15 from source.
if [ ! -x go/bin/go ]; then
  echo ">> [1/3] building Go 1.14.15"
  rm -rf go
  git clone --depth 1 --branch go1.14.15 https://github.com/golang/go.git go
  (cd go/src && GOROOT_BOOTSTRAP="$(go env GOROOT)" ./make.bash)
else
  echo ">> [1/3] Go 1.14.15 already built"
fi

# 2. compiler-rt at the patch base, patched, race runtime built.
SYSO=llvm/compiler-rt/lib/tsan/go/race_linux_amd64.syso
if [ ! -f "$SYSO" ]; then
  echo ">> [2/3] building the patched TSan runtime"
  if [ ! -d llvm/.git ]; then
    rm -rf llvm
    git clone --filter=blob:none --no-checkout https://github.com/llvm/llvm-project.git llvm
  fi
  # only compiler-rt is needed; sparse checkout fetches its files in one go
  (cd llvm && git sparse-checkout set compiler-rt && git checkout -q -f "$LLVM_COMMIT")
  if ! grep -q "define GRACE" llvm/compiler-rt/lib/tsan/go/tsan_go.cpp; then
    sed 's/\r$//' "$REPO/src/tsan_patch.diff" > "$TC/tsan_patch.lf.diff"   # CRLF breaks git apply
    (cd llvm && git apply --directory=compiler-rt "$TC/tsan_patch.lf.diff")
  fi
  (cd llvm/compiler-rt/lib/tsan/go && ./buildgo.sh > "$TC/buildgo.log" 2>&1) \
    || { echo "buildgo.sh failed, see $TC/buildgo.log"; exit 1; }
else
  echo ">> [2/3] patched TSan already built"
fi

# 3. Swap it into Go 1.14.15 (keep the original next to it).
echo ">> [3/3] installing the patched runtime into Go 1.14.15"
R=go/src/runtime/race
[ -f "$R/race_linux_amd64.syso.orig" ] || cp "$R/race_linux_amd64.syso" "$R/race_linux_amd64.syso.orig"
cp "$SYSO" "$R/race_linux_amd64.syso"

echo
echo ">> done. Smoke test on races/b_wr.go:"
bash "$REPO/grace_go.sh" "$REPO/races/b_wr.go"
