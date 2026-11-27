#!/usr/bin/env bash
# Cross-build Ship of Harkinian for the DragonBox Pyra.
#
# Assets are NOT generated here. ZAPD would be an armhf binary and cannot run on
# the build host, so soh.o2r / oot.o2r must be produced in a native build tree
# first and copied into build-pyra/soh/ - the same split the Switch and Wii U
# builds use (docs/BUILDING.md) and that CI uses for Linux.
#
#   ./scripts/pyra/build.sh image      build the cross container
#   ./scripts/pyra/build.sh configure  configure build-pyra/
#   ./scripts/pyra/build.sh build      compile
#   ./scripts/pyra/build.sh shell      interactive shell in the container
#   ./scripts/pyra/build.sh fdguard    build the descriptor tracer (docs/pyra/10-...)
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# PYRA_DEBIAN=bookworm: the Debian 12 image (glibc 2.36) the DBP is built in, for
# the stock bookworm card. Run `image` once with it set; the default tree becomes
# build-pyra-bookworm so it never mixes with the trixie objects.
DEBIAN="${PYRA_DEBIAN:-trixie}"
case "$DEBIAN" in
  trixie)   IMAGE=soh-pyra-cross;          DEFAULT_DIR=build-pyra ;;
  bookworm) IMAGE=soh-pyra-cross-bookworm; DEFAULT_DIR=build-pyra-bookworm ;;
  *) echo "unknown PYRA_DEBIAN: $DEBIAN (trixie|bookworm)" >&2; exit 1 ;;
esac
# PYRA_BUILD_DIR: a second tree beside build-pyra, e.g. the counter-free harness build (report 12).
BUILD_DIR="${PYRA_BUILD_DIR:-$DEFAULT_DIR}"
# Proprietary PowerVR SGX driver (TI TSPA licence), needed only so the linker can
# resolve libGLESv2.so.1; the binary loads the Pyra's own copy at runtime. Kept
# outside the repo and mounted read-only. CI points this at the stock .deb.
DDK="${PYRA_DDK:-$HOME/.cache/pyra-ddk}"

run() {
  local net=()
  [[ "${1:-}" == "--net" ]] && { shift; net=(); }
  docker run --rm -i \
    --user "$(id -u):$(id -g)" \
    -e HOME=/tmp \
    -v "$REPO:/src" \
    -v "$DDK:/opt/omap5-sgx-ddk-um-linux:ro" \
    -w /src "${net[@]}" "$IMAGE" "$@"
}

case "${1:-build}" in
  image)
    docker build -t "$IMAGE" --build-arg DEBIAN="$DEBIAN" \
      -f "$REPO/scripts/pyra/Dockerfile" "$REPO/scripts/pyra"
    ;;
  configure)
    [[ -d "$DDK/lib" ]] || { echo "PowerVR DDK not found at $DDK" >&2
                             echo "  rsync -a pyra@<host>:/opt/omap5-sgx-ddk-um-linux/ $DDK/" >&2; exit 1; }
    run cmake -S /src -B "/src/$BUILD_DIR" -GNinja \
        -DCMAKE_TOOLCHAIN_FILE=/src/CMake/toolchains/pyra-armhf.cmake \
        -DPYRA=ON \
        -DPYRA_DDK_ROOT=/opt/omap5-sgx-ddk-um-linux \
        -DCMAKE_BUILD_TYPE=Release \
        "${@:2}"
    ;;
  build)
    run cmake --build "/src/$BUILD_DIR" "${@:2}"
    ;;
  fdguard)
    # LD_PRELOAD shim that names whoever closes the log's descriptor. Report 10 section 10.3.
    run arm-linux-gnueabihf-gcc -shared -fPIC -O1 -g -funwind-tables \
        -o "/src/$BUILD_DIR/fdguard.so" /src/scripts/pyra/fdguard.c -ldl -lpthread
    echo "built $BUILD_DIR/fdguard.so"
    ;;
  allocshim)
    # LD_PRELOAD allocation counter and call-site binner. Report 8 section 8.31.
    run arm-linux-gnueabihf-gcc -shared -fPIC -O2 -Wall \
        -o "/src/$BUILD_DIR/allocshim.so" /src/scripts/pyra/allocshim.c -ldl
    echo "built $BUILD_DIR/allocshim.so"
    ;;
  shell)
    docker run --rm -it --user "$(id -u):$(id -g)" -e HOME=/tmp \
      -v "$REPO:/src" -v "$DDK:/opt/omap5-sgx-ddk-um-linux:ro" -w /src "$IMAGE" bash
    ;;
  *) echo "usage: $0 {image|configure|build|fdguard|allocshim|shell}" >&2; exit 1 ;;
esac
