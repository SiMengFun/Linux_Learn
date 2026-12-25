#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
sdk=${RK_SDK:-"$HOME/Tspi/linux/tspi_linux_repo_sdk"}
sdk=$(cd "$sdk" && pwd)
toolchain="$sdk/prebuilts/gcc/linux-x86/aarch64/gcc-linaro-6.3.1-2017.05-x86_64_aarch64-linux-gnu"
export PATH="$toolchain/bin:$PATH"
compiler=$(command -v aarch64-linux-gnu-g++) || {
  echo "找不到 aarch64-linux-gnu-g++，请检查 RK_SDK 或 PATH" >&2
  exit 1
}
mkdir -p build
cd build
cmake .. -DSDK_DIR="$sdk" -DCMAKE_CXX_COMPILER="$compiler" -DCMAKE_BUILD_TYPE=Release
make -j"${JOBS:-4}"
make install
