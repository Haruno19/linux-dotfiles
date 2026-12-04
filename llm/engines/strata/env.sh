# source this: ROCm 7.14 (TheRock gfx101X-dgpu wheels in Strata's .venv) for building and running Strata on the
# RX 5700 XT (gfx1010, not officially supported by ROCm; the gfx101X-dgpu nightlies cover it).
STRATA_HOME=${STRATA_HOME:-/mnt/NVME/models/engines/strata}
_sp=$STRATA_HOME/.venv/lib/python3.14/site-packages
export ROCM_PATH=$_sp/_rocm_sdk_devel HIP_PATH=$_sp/_rocm_sdk_devel
export HIP_PLATFORM=amd HIP_COMPILER=clang HIP_RUNTIME=rocclr
export ROCM_LIBS=$_sp/_rocm_sdk_libraries_gfx101X_dgpu
export LD_LIBRARY_PATH=$ROCM_PATH/lib:$ROCM_LIBS/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
export PATH=$ROCM_PATH/bin:$ROCM_PATH/lib/llvm/bin:$PATH
unset _sp
