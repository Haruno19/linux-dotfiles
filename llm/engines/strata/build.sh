#!/bin/bash
# Install or rebuild Strata's engines with HIP for the RX 5700 XT (gfx1010):
#   strata-inkling  (Inkling 2 Mini)        -> $STRATA_HOME/build-hip/src/inkling2/strata-inkling
#   strata-q4-lite  (Qwen4-35B-A3B .strata) -> $STRATA_HOME/build-q4-hip/strata-q4-lite (builds unpatched on gfx1010)
# run by `llm` for models with ENGINE=strata (STRATA_ENGINE=inkling or q4-lite).
#   build.sh            clone (if missing), venv + ROCm wheels + server deps (if missing), patch, build both
#   STRATA_REF=<commit> build.sh   another Strata commit (default: the one tested here)
set -euo pipefail
HERE=$(dirname "$(readlink -f "$0")")
STRATA_HOME=${STRATA_HOME:-/mnt/NVME/models/engines/strata}
STRATA_REF=${STRATA_REF:-3f72fa282}     # v0.2.29 (engines 0.1.77), tested 2026-12-11 (Inkling SQ-10, Qwen4 Compact)
ROCM_INDEX=https://rocm.nightlies.amd.com/v2/gfx101X-dgpu/
ROCM_VER=7.14.0a20260608

if [ ! -d "$STRATA_HOME/.git" ]; then
  git clone https://github.com/Niko1221/Strata "$STRATA_HOME"
fi
cd "$STRATA_HOME"
git rev-parse -q --verify "$STRATA_REF^{commit}" >/dev/null || git fetch origin
# take our own patch out first so the checkout is clean
if git apply -R --check "$HERE/gfx1010-fdot2.patch" 2>/dev/null; then git apply -R "$HERE/gfx1010-fdot2.patch"; fi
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
for b in build-hip:engine build-q4-hip:engine/src/q4lite; do
  if [ -f "${b%%:*}/CMakeCache.txt" ] && ! grep -q "^CMAKE_HOME_DIRECTORY:INTERNAL=$STRATA_HOME/${b#*:}$" "${b%%:*}/CMakeCache.txt"; then
    rm -rf "${b%%:*}"
  fi
done
BC=$ROCM_PATH/lib/llvm/amdgcn/bitcode
HIPC=(-DCMAKE_HIP_COMPILER="$ROCM_PATH/lib/llvm/bin/clang++" -DCMAKE_HIP_COMPILER_ROCM_ROOT="$ROCM_PATH"
      -DCMAKE_PREFIX_PATH="$ROCM_PATH;$ROCM_LIBS"
      -DCMAKE_HIP_FLAGS="-isystem $ROCM_PATH/include --rocm-path=$ROCM_PATH --rocm-device-lib-path=$BC")

cmake -S engine -B build-hip -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DSTRATA_ENABLE_HIP=ON -DSTRATA_ENABLE_CUDA=OFF -DSTRATA_BUILD_TESTS=OFF \
  -DSTRATA_BUILD_INKLING=ON -DSTRATA_BUILD_HY4=OFF -DSTRATA_Q6K_EXPERTS=ON \
  -DCMAKE_HIP_ARCHITECTURES=gfx1010 "${HIPC[@]}"
cmake --build build-hip --target strata-inkling -j6

# the Qwen4 engine is its own CMake project (engine/src/q4lite); RDNA1 is not in its list but compiles as is
cmake -S engine/src/q4lite -B build-q4-hip -G Ninja -DCMAKE_BUILD_TYPE=Release \
  -DQ4LITE_HIP=ON -DQ4LITE_HIP_ARCH=gfx1010 "${HIPC[@]}"
cmake --build build-q4-hip --target strata-q4-lite -j6

build-hip/src/inkling2/strata-inkling --version
build-q4-hip/strata-q4-lite --version
