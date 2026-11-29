#!/usr/bin/env bash
# Package Ship of Harkinian as a DBP for the DragonBox Pyra app store
# (pyra-handheld.com/repo/apps). One package runs on both the stock bookworm image
# and trixie.
#
#   ./scripts/pyra/package-dbp.sh [version]
#
# Output: _packages/soh-pyra_<version>.dbp, and the unpacked tree in
# build-dbp/stage/, which also runs as-is (./soh-pyra.launch).
#
# The .deb (package.sh) is the other way to install; the two don't share saves.
#
# Needs a *portable* build from the bookworm image (build.sh PYRA_DEBIAN=bookworm):
# glibc 2.36, so the stock card can load it. Portable, not NON_PORTABLE like the
# .deb: a DBP has no fixed install path, so soh.elf must find soh.o2r and assets/
# beside itself (/proc/self/exe) and keep its data in SHIP_HOME, which the launcher
# points at the package's appdata.
#
#   PYRA_DEBIAN=bookworm ./scripts/pyra/build.sh image        # once
#   PYRA_DEBIAN=bookworm ./scripts/pyra/build.sh configure -DNON_PORTABLE=OFF
#   PYRA_DEBIAN=bookworm ./scripts/pyra/build.sh build -j"$(nproc)"
#
# soh.o2r comes from the native GenerateSohOtr build, as for the .deb (package.sh).
#
# A DBP is a squashfs image with a zip appended that holds meta/default.desktop and
# icons/; the zip's offsets are not adjusted for the squashfs in front, as in the
# store's own packages. dbp-run mounts the image, overlays the appdata folder on it,
# puts the image's lib/ on LD_LIBRARY_PATH (/etc/dbp/run_script) and runs Exec.
#
# lib/ holds:
# - The four libraries soh.elf links that trixie has under other SONAMEs
#   (libzip.so.4, libtinyxml2.so.9, libspdlog.so.1.10, libfmt.so.9), copied from the
#   build image. Their own deps (libcrypto.so.3, libbz2, libz, libstdc++) are on both
#   releases. Store packages usually rely on stock libraries instead, which works
#   on bookworm only.
# - libpvrDRI3WSEGL.so with its double close removed. The SGX driver's X11 window
#   system closes every buffer's dma-buf descriptor a second time in destroy_buffer,
#   after libxcb already closed it; whatever owns that number by then loses it - in
#   this port, once, a save file (docs/pyra/10-save-file-corruption.md). The driver
#   dlopens it by bare name (/etc/powervr.ini), so this copy wins for this process
#   only. It is the stock bookworm 0.5 build with the one blx close@plt replaced by
#   two Thumb NOPs, byte for byte the copy mupen64-performance-enhancement's DBP
#   ships (its harness/package.sh), which runs on trixie as well.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
IMAGE=soh-pyra-cross-bookworm
BUILD_DIR="${PYRA_BUILD_DIR:-build-pyra-bookworm}"
BIN="$REPO/$BUILD_DIR/soh/soh.elf"
SOH_OTR="$REPO/soh.o2r"
PKG_NAME=soh-pyra
WORK="$REPO/build-dbp"
STAGE="$WORK/stage"
# Same version rule as package.sh: the pyra-v tag, plus git describe's suffix past it,
# with -rcN as ~rcN in the package and -rcN in the file name.
VERSION="${1:-$(git -C "$REPO" describe --tags --always --match 'pyra-v*' 2>/dev/null | sed -e 's/^pyra-v//' -e 's/-rc\([0-9]*\)/~rc\1/')}"
VERSION="${VERSION:-0.0.0}"
OUT="$REPO/_packages/${PKG_NAME}_${VERSION//\~/-}.dbp"

WSEGL_DEB="${WSEGL_DEB:-$REPO/../pyra-packages-archive/packages.pyra-handheld.com/bookworm/dri3wsegl-pyra_0.5_armhf.deb}"
WSEGL_SHA_STOCK=1b3fa32673ab4ebcb2b59c9d360102882cb3decae73a7eb3a83bab930dbf6a64
WSEGL_SHA_FIXED=52922bcb656ac2b7346ed9c52f1a80950a0de44c8e8c8ba816dbea768bb86c20
WSEGL_CLOSE=$((0x165e))   # destroy_buffer: blx close@plt (f7ff ee66)

[[ -f "$BIN" ]] || { echo "not built: $BIN (see this script's header)" >&2; exit 1; }
[[ -f "$SOH_OTR" ]] || { echo "not built: $SOH_OTR (see package.sh's header)" >&2; exit 1; }
[[ -f "$WSEGL_DEB" ]] || { echo "no $WSEGL_DEB (set WSEGL_DEB)" >&2; exit 1; }
# A NON_PORTABLE binary would look for its assets under the .deb's install prefix.
if strings "$BIN" | grep -q '^/usr/lib/soh-pyra$'; then
  echo "$BIN is a NON_PORTABLE build; reconfigure with -DNON_PORTABLE=OFF" >&2; exit 1
fi

rm -rf "$WORK"
mkdir -p "$STAGE/lib" "$STAGE/assets/xml" "$STAGE/licenses" "$WORK/meta/meta" "$WORK/meta/icons" \
         "$(dirname "$OUT")"

install -m 755 "$BIN" "$STAGE/soh.elf"
install -m 644 "$SOH_OTR" "$STAGE/soh.o2r"
# The extractor's ROM definitions, laid out as package.sh does (Extract.cpp CallZapd).
cp -r "$REPO/soh/assets/extractor/." "$STAGE/assets/"
cp -r "$REPO/soh/assets/xml/." "$STAGE/assets/xml/"
install -m 755 "$REPO/scripts/pyra/packaging/dbp/soh-pyra.launch" "$STAGE/"
for c in libultraship ZAPDTR OTRExporter; do
  install -D -m 644 "$REPO/$c/LICENSE" "$STAGE/licenses/$c/LICENSE"
done
cat >"$STAGE/licenses/README.txt" <<EOF
Ship of Harkinian, Pyra port: https://github.com/daniel-mcdonough/Shipwright-pyra
($(git -C "$REPO" describe --tags --always --dirty)). Upstream: https://github.com/HarbourMasters/Shipwright
The libraries in lib/ are Debian 12 (bookworm) armhf packages; their copyright
files are beside this one. lib/libpvrDRI3WSEGL.so is dri3wsegl-pyra 0.5 with one
call patched out (see scripts/pyra/package-dbp.sh in the repository).
EOF

# ---- fixed WSEGL (see the header)
mkdir -p "$WORK/wsegl"
(cd "$WORK/wsegl" && ar x "$WSEGL_DEB" && tar xf data.tar.*)
w="$WORK/wsegl/usr/lib/libpvrDRI3WSEGL.so"
[[ "$(sha256sum "$w" | cut -d' ' -f1)" == "$WSEGL_SHA_STOCK" ]] || { echo "$WSEGL_DEB: not the known 0.5 build" >&2; exit 1; }
[[ "$(od -An -tx1 -j $WSEGL_CLOSE -N4 "$w" | tr -d ' \n')" == fff766ee ]] || { echo "WSEGL: unexpected bytes" >&2; exit 1; }
cp "$w" "$STAGE/lib/libpvrDRI3WSEGL.so"
printf '\000\277\000\277' | dd of="$STAGE/lib/libpvrDRI3WSEGL.so" bs=1 seek=$WSEGL_CLOSE conv=notrunc status=none
[[ "$(sha256sum "$STAGE/lib/libpvrDRI3WSEGL.so" | cut -d' ' -f1)" == "$WSEGL_SHA_FIXED" ]] \
  || { echo "WSEGL: patched file has the wrong sha256" >&2; exit 1; }
install -D -m 644 "$WORK/wsegl/usr/share/doc/dri3wsegl-pyra/copyright" "$STAGE/licenses/dri3wsegl/copyright"

# ---- metadata
sed "s/@VERSION@/$VERSION/" "$REPO/scripts/pyra/packaging/dbp/default.desktop" >"$WORK/meta/meta/default.desktop"
magick "$REPO/soh/macosx/sohIcon.png" -resize 128x128 "$WORK/meta/icons/icon.png"

docker run --rm -i --user "$(id -u):$(id -g)" -v "$REPO:/src" -w /src "$IMAGE" bash -s <<'SCRIPT'
set -euo pipefail
S=/src/build-dbp/stage
for l in libzip.so.4 libtinyxml2.so.9 libspdlog.so.1.10 libfmt.so.9; do
  cp -L "/usr/lib/arm-linux-gnueabihf/$l" "$S/lib/"
  pkg="$(dpkg -S "$(readlink -f "/usr/lib/arm-linux-gnueabihf/$l")" | cut -d: -f1)"
  install -D -m 644 "/usr/share/doc/$pkg/copyright" "$S/licenses/$pkg/copyright"
done
# Debug sections only; the code is what was built and tested.
arm-linux-gnueabihf-strip --strip-debug "$S/soh.elf"
# trixie's glibc won't load anything that asks for an executable stack.
for f in "$S/soh.elf" "$S"/lib/*; do
  readelf -lW "$f" | grep -q 'GNU_STACK.* RWE ' && { echo "executable stack: $f" >&2; exit 1; }
done
mksquashfs "$S" /src/build-dbp/fs.sqsh -comp xz -all-root -noappend -no-progress >/dev/null
cd /src/build-dbp/meta && zip -qrX ../meta.zip meta icons
SCRIPT

cat "$WORK/fs.sqsh" "$WORK/meta.zip" >"$OUT"
echo "$OUT ($(du -h "$OUT" | cut -f1))"
