# The patched-TSan pipeline (Linux only, so it runs in Docker).
# Tested natively on Linux on 2026-11-18 with exactly these versions
# (see docs/setup.md); the Docker build itself has not been run yet.
#
#   docker build -t grace-lab .
#   docker run --rm -v "${PWD}:/grace" grace-lab bash /grace/run_tsan_pipeline.sh
#
# Versions:
# - Go 1.14.15 (the image below). Go 1.16+ calls __tsan_release_acquire for
#   channels (Fava's fix), which t2g.py does not understand.
# - compiler-rt at llvm-project 080d046c91d2 (2020-03-24). This is the last
#   commit before "tsan: Adding releaseAcquire() to ThreadClock", and it is
#   the base the patch was written against (blob f5998c0c7 of tsan_go.cpp).
FROM golang:1.14-buster
RUN sed -i 's|deb.debian.org|archive.debian.org|g; /security/d' /etc/apt/sources.list \
 && apt-get update && apt-get install -y git python3 build-essential
RUN git clone --filter=blob:none --no-checkout https://github.com/llvm/llvm-project.git /llvm \
 && cd /llvm && git checkout 080d046c91d26bd3b0afba817cf5c2f99d1288ff -- compiler-rt
COPY src/tsan_patch.diff /tmp/tsan_patch.diff
# A Windows checkout has CRLF line endings; git apply needs LF.
RUN sed -i 's/\r$//' /tmp/tsan_patch.diff \
 && cd /llvm && git apply --directory=compiler-rt /tmp/tsan_patch.diff
RUN cd /llvm/compiler-rt/lib/tsan/go && ./buildgo.sh
RUN RACE=$(go env GOROOT)/src/runtime/race \
 && cp $RACE/race_linux_amd64.syso $RACE/race_linux_amd64.syso.orig \
 && cp /llvm/compiler-rt/lib/tsan/go/race_linux_amd64.syso $RACE/
ENV GO111MODULE=off
# grace_go.sh looks for Go in $GRACE_TOOLCHAIN/go; in this image it is /usr/local/go
ENV GRACE_TOOLCHAIN=/usr/local
WORKDIR /grace
