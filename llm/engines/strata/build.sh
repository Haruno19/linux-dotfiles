#!/bin/bash
# Install or rebuild Strata's Inkling engine (strata-inkling) with HIP for the RX 5700 XT (gfx1010).
#   build.sh            clone (if missing), venv + ROCm wheels + server deps (if missing), patch, build
#   STRATA_REF=<commit> build.sh   another Strata commit (default: the one tested here)
# Result: $STRATA_HOME/build-hip/src/inkling2/strata-inkling, run by `llm` for models with ENGINE=strata.
set -euo pipefail
HERE=$(dirname "$(readlink -f "$0")")
STRATA_HOME=${STRATA_HOME:-/mnt/NVME/models/engines/strata}
STRATA_REF=${STRATA_REF:-067c61c}       # v0.2.26, tested 2026-12-04
ROCM_INDEX=https://rocm.nightlies.amd.com/v2/gfx101X-dgpu/
ROCM_VER=7.14.0a20260608

if [ ! -d "$STRATA_HOME/.git" ]; then
  git clone https://github.com/Niko1221/Strata "$STRATA_HOME"
fi
cd "$STRATA_HOME"
git rev-parse -q --verify "$STRATA_REF^{commit}" >/dev/null || git fetch origin
git -c advice.detachedHead=false checkout -q "$STRATA_REF" 2>/dev/null || { echo "local changes; stash them first" >&2; exit 1; }

if [ ! -x .venv/bin/python ]; then
  python3.14 -m venv .venv
  .venv/bin/pip install -q --index-url "$ROCM_INDEX" "rocm[libraries,devel]==$ROCM_VER"
fi
.venv/bin/pip install -q -r terminal/requirements.txt

# gfx1010 has no v_dot2_f32_f16 (dot10-insts): scalar fallback for fdot2
if git apply --check "$HERE/gfx1010-fdot2.patch" 2>/dev/null; then git apply "$HERE/gfx1010-fdot2.patch"; fi

source "$HERE/env.sh"
# a build dir configured at another path (the folder was moved) must be configured again
if [ -f build-hip/CMakeCache.txt ] && ! grep -q "^CMAKE_HOME_DIRECTORY:INTERNAL=$STRATA_HOME/engine$" build-hip/CMakeCache.txt; then
  rm -rf build-hip
fi
BC=$ROCM_PATH/lib/llvm/amdgcn/bitcode
cmake -S engine -B build-hip -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DSTRATA_ENABLE_HIP=ON -DSTRATA_ENABLE_CUDA=OFF -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_BUILD_INKLING=ON -DSTRATA_BUILD_HY4=OFF -DSTRATA_Q6K_EXPERTS=ON \
  -DCMAKE_HIP_ARCHITECTURES=gfx1010 \
  -DCMAKE_HIP_COMPILER="$ROCM_PATH/lib/llvm/bin/clang++" -DCMAKE_HIP_COMPILER_ROCM_ROOT="$ROCM_PATH" \
  -DCMAKE_PREFIX_PATH="$ROCM_PATH;$ROCM_LIBS" \
  -DCMAKE_HIP_FLAGS="-isystem $ROCM_PATH/include --rocm-path=$ROCM_PATH --rocm-device-lib-path=$BC"
cmake --build build-hip --target strata-inkling -j6
build-hip/src/inkling2/strata-inkling --version
