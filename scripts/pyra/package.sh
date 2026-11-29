#!/usr/bin/env bash
# Assemble a .deb for the DragonBox Pyra from an already cross-built soh.elf.
#
# This is not a dpkg-buildpackage source build: the cross toolchain links against
# the proprietary PowerVR DDK (scripts/pyra/build.sh's configure step mounts it
# from outside the repo), which a stock Debian builder can't reproduce. This
# assembles the binary package tree by hand instead and calls dpkg-deb inside the
# same soh-pyra-cross container used to build, since the host (this machine) may
# not have dpkg-deb at all.
#
# Needs a build configured for a real install, not the benchmark harness - the
# benchmark binary resolves its o2r/save path, and the extractor's ZAPD call,
# relative to the current directory and argv0 (scripts/pyra/bench.sh deploys
# soh.elf next to oot.o2r/soh.o2r/assets/ and cd's into that directory before
# running it). A packaged binary launches from /usr/lib with nothing relative
# beside it, so it needs:
#
#   -DNON_PORTABLE=ON                        Context::GetAppDirectoryPath() (saves,
#                                             config, o2r lookup) resolves through
#                                             SDL_GetPrefPath() to ~/.local/share/soh
#                                             instead of falling back to ".".
#   -DCMAKE_INSTALL_PREFIX=$INSTALL_PREFIX   Context::GetAppBundlePath() (where the
#                                             extractor finds assets/xml to turn a
#                                             ROM into oot.o2r) becomes this fixed
#                                             path instead of being read off
#                                             /proc/self/exe - which would otherwise
#                                             still work, but only by accident of
#                                             NON_PORTABLE pinning both at once.
#                                             It must equal where this script
#                                             installs soh.elf, below.
#
#   PYRA_BUILD_DIR=build-pyra-release ./scripts/pyra/build.sh configure \
#       -DNON_PORTABLE=ON -DCMAKE_INSTALL_PREFIX=/usr/lib/soh-pyra
#   PYRA_BUILD_DIR=build-pyra-release ./scripts/pyra/build.sh build -j"$(nproc)"
#
# soh.o2r needs a separate native (host-arch) build first, same as CI's
# generate-soh-otr job (.github/workflows/pyra.yml) - ZAPD can't run on armhf, and
# unlike oot.o2r, soh.o2r is the project's own asset set (--norom), not ROM data,
# so it's fine to generate once here and ship in the package:
#
#   cmake --no-warn-unused-cli -H. -Bbuild-native -GNinja -DCMAKE_BUILD_TYPE:STRING=Release
#   cmake --build build-native --target GenerateSohOtr -j"$(nproc)"   # writes ./soh.o2r
#
#   ./scripts/pyra/package.sh
#
# A ROM is still needed on first run to generate oot.o2r - this package can't
# ship or auto-produce that part, only the game binary, its launcher, and the
# extractor assets and soh.o2r needed to turn a ROM into one.
#
# Install on the device with: sudo apt install ./_packages/soh-pyra_<version>_armhf.deb
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IMAGE=soh-pyra-cross
BUILD_DIR="${PYRA_BUILD_DIR:-build-pyra-release}"
BIN="$REPO/$BUILD_DIR/soh/soh.elf"
SOH_OTR="$REPO/soh.o2r"
PKG_NAME=soh-pyra
ARCH=armhf
# Must match -DCMAKE_INSTALL_PREFIX from the configure step above.
INSTALL_PREFIX="/usr/lib/$PKG_NAME"
# Relative to $REPO, matching CPACK_OUTPUT_FILE_PREFIX in CMake/Packaging.cmake -
# it has to stay relative since the build happens inside the container at /src.
OUT_DIR="_packages"

# A release candidate tag (pyra-v0.2.1-rc1) becomes 0.2.1~rc1, which dpkg sorts
# below 0.2.1; "-rc1" would be read as a Debian revision and sort above it, so
# apt would never upgrade the candidate to the release. Git tags can't hold "~".
# The file name keeps "-rc1": GitHub rewrites "~" in release asset names.
# Drop the "pyra-v" tag prefix (see pyra-v0.2.0) rather than the dash-count
# suffix git describe adds past the tag - Debian version syntax allows it fine
# and it's useful: a package off an untagged commit is still traceable.
VERSION="${PKG_VERSION:-$(git -C "$REPO" describe --tags --always --match 'pyra-v*' 2>/dev/null | sed -e 's/^pyra-v//' -e 's/-rc\([0-9]*\)/~rc\1/')}"
VERSION="${VERSION:-0.0.0}"

[[ -f "$BIN" ]] || {
  echo "not built: $BIN" >&2
  echo "see the header of this script for the configure/build invocation" >&2
  exit 1
}
[[ -f "$SOH_OTR" ]] || {
  echo "not built: $SOH_OTR" >&2
  echo "see the header of this script for the native GenerateSohOtr step" >&2
  exit 1
}

docker run --rm -i \
  --user "$(id -u):$(id -g)" \
  -e HOME=/tmp \
  -v "$REPO:/src" \
  -w /src "$IMAGE" bash -s -- "$BUILD_DIR" "$PKG_NAME" "$ARCH" "$VERSION" "$OUT_DIR" "$INSTALL_PREFIX" <<'SCRIPT'
set -euo pipefail
BUILD_DIR="$1" PKG_NAME="$2" ARCH="$3" VERSION="$4" OUT_DIR="$5" INSTALL_PREFIX="$6"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
chmod 755 "$STAGE"

PREFIX_DIR="$STAGE$INSTALL_PREFIX"
install -d "$STAGE/DEBIAN" \
           "$PREFIX_DIR" \
           "$PREFIX_DIR/assets/xml" \
           "$STAGE/usr/games" \
           "$STAGE/usr/share/applications" \
           "$STAGE/usr/share/pixmaps"

install -m 755 "/src/$BUILD_DIR/soh/soh.elf" "$PREFIX_DIR/soh.elf"
install -m 644 "/src/soh.o2r" "$PREFIX_DIR/soh.o2r"
# The extractor symlinks $installPath/assets into a tempdir and ZAPDs a ROM
# against it (soh/soh/Extractor/Extract.cpp CallZapd) - assets/xml here is
# ZAPDTR's own extraction definitions, assets/ everything else is the ROM
# version configs, both unpacked flat to match soh/assets/{extractor,xml}.
cp -r /src/soh/assets/extractor/. "$PREFIX_DIR/assets/"
cp -r /src/soh/assets/xml/. "$PREFIX_DIR/assets/xml/"
install -m 755 /src/scripts/pyra/packaging/soh-launch.sh "$STAGE/usr/games/soh"
sed -i "s|@INSTALL_PREFIX@|$INSTALL_PREFIX|" "$STAGE/usr/games/soh"
install -m 644 /src/scripts/pyra/packaging/soh-pyra.desktop "$STAGE/usr/share/applications/soh-pyra.desktop"
install -m 644 /src/soh/macosx/sohIcon.png "$STAGE/usr/share/pixmaps/soh-pyra.png"

# Resolved from the cross container's own dpkg database against soh.elf's
# NEEDED entries (objdump -p | grep NEEDED), not guessed - trixie's t64 ABI
# transition renamed several of these (e.g. libpng16-16t64) from what an older
# Debian release would use. omap5-sgx-ddk-um-linux is on packages.pyra-handheld.com,
# not a stock Debian mirror, but it is a real apt package on the device, not
# something only this build can see.
cat > "$STAGE/DEBIAN/control" <<EOF
Package: $PKG_NAME
Version: $VERSION
Architecture: $ARCH
Section: games
Priority: optional
Maintainer: soh-pyra maintainers <soh-pyra@example.invalid>
Depends: libsdl2-2.0-0, libbz2-1.0, libfmt10, libogg0, libopusfile0, libpng16-16t64, libspdlog1.15, libtinyxml2-11, libvorbisfile3, zlib1g, libzip5, libstdc++6, libgcc-s1, omap5-sgx-ddk-um-linux
Description: Ship of Harkinian, packaged for the DragonBox Pyra
 A reverse-engineered PC port of Ocarina of Time, cross-built for the Pyra's
 armhf/GLES2 stack. The 'soh' command and the app menu entry both set the env
 vars the PowerVR DDK needs. soh.o2r (the project's own assets) is bundled; a
 ROM of your own is still required on first run, to generate oot.o2r into
 ~/.local/share/soh.
EOF

mkdir -p "/src/$OUT_DIR"
OUT="/src/$OUT_DIR/${PKG_NAME}_${VERSION//\~/-}_${ARCH}.deb"
dpkg-deb --root-owner-group --build "$STAGE" "$OUT"
echo "built: $OUT"
SCRIPT
