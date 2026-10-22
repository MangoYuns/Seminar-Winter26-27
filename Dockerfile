# Phase 4: the patched-TSan pipeline (Linux only, so it runs in Docker).
# Pins Go and the LLVM/TSan sources to early 2020, when Grace was written.
# UNTESTED: expect to adjust the Go tag or the LLVM date if the patch or
# build fails (see README).
#
#   docker build -t grace-lab .
#   docker run -it -v "${PWD}\races:/races" grace-lab bash
FROM golang:1.14-buster
RUN sed -i 's|deb.debian.org|archive.debian.org|g; /security/d' /etc/apt/sources.list \
 && apt-get update && apt-get install -y git clang python3 build-essential
RUN git clone --filter=blob:none https://github.com/llvm/llvm-project.git /llvm \
 && cd /llvm && git checkout $(git rev-list -n1 --before=2020-01-15 origin/main)
COPY . /grace
RUN cd /llvm && git apply --directory=compiler-rt /grace/src/tsan_patch.diff
RUN cd /llvm/compiler-rt/lib/tsan/go && ./buildgo.sh
RUN RACE=$(go env GOROOT)/src/runtime/race \
 && cp $RACE/race_linux_amd64.syso $RACE/race_linux_amd64.syso.orig \
 && cp /llvm/compiler-rt/lib/tsan/go/race_linux_amd64.syso $RACE/
WORKDIR /grace/src
# Inside the container:
#   go run -race examples/producer_consumers.go 2> trace.txt
#   python3 t2g.py trace.txt
#   go run -race /races/b_asym_chan.go 2> /races/trace_b.txt
#   python3 t2g.py /races/trace_b.txt      # telemetry is built into grace.py
