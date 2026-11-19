#!/bin/sh
# Installed as /usr/games/soh by the soh-pyra .deb (scripts/pyra/package.sh),
# which fills in @INSTALL_PREFIX@ to match how it was built.
#
# Without SDL_VIDEO_GL_DRIVER, SDL loads libGLESv2.so.2, which resolves through
# glvnd to Mesa and renders in software on llvmpipe - it still runs and still
# reports a frame rate, but the frame rate is meaningless. The DDK's real SONAME
# is .so.1; this is the same override scripts/pyra/bench.sh uses for the same
# reason. DISPLAY/XAUTHORITY are left alone - they're already correct when
# launched from a logged-in desktop session.
export SDL_VIDEO_X11_FORCE_EGL=1
export SDL_VIDEO_GL_DRIVER=/opt/omap5-sgx-ddk-um-linux/lib/libGLESv2.so.1

INSTALL_PREFIX="@INSTALL_PREFIX@"
DATA_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/soh"

# soh.o2r is this build's own asset set, not ROM data (see package.sh) - it's
# bundled read-only under $INSTALL_PREFIX, but the game only looks for its main
# archive under $DATA_DIR (Context::GetAppDirectoryPath, NON_PORTABLE build).
# Copy it in once; never overwrite - a newer soh.o2r ships as a version bump,
# not silently, and this must never touch oot.o2r or Save/ beside it.
if [ ! -e "$DATA_DIR/soh.o2r" ]; then
    mkdir -p "$DATA_DIR"
    cp "$INSTALL_PREFIX/soh.o2r" "$DATA_DIR/soh.o2r"
fi

exec "$INSTALL_PREFIX/soh.elf" "$@"
