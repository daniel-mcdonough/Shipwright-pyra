# Cross-compilation environment for the DragonBox Pyra (armhf / Cortex-A15).
#
# Debian 13 (trixie) matches the Pyra's own userland, so the armhf multiarch
# packages installed here are the same versions the device runs. That avoids
# needing a sysroot rsynced off the device for anything except the proprietary
# PowerVR SGX driver, which is not in Debian.
# --platform pins the build host's architecture. BuildKit already checks the
# platform of a local base image, but the legacy builder (DOCKER_BUILDKIT=0)
# reuses a debian:trixie tag that another project pulled as arm/v7, and binfmt
# then runs the whole toolchain under qemu-user without any error.
#
# DEBIAN=bookworm (build.sh with PYRA_DEBIAN=bookworm) builds the same
# environment on Debian 12 for the stock bookworm image and the DBP
# (package-dbp.sh): glibc 2.36 and GCC 12, so no GLIBC_2.38 symbols. The
# library SONAMEs differ from trixie's, which is why the DBP bundles them.
ARG DEBIAN=trixie
FROM --platform=$BUILDPLATFORM debian:${DEBIAN}
ARG DEBIAN

ENV DEBIAN_FRONTEND=noninteractive

RUN dpkg --add-architecture armhf && apt-get update && apt-get install -y --no-install-recommends \
      crossbuild-essential-armhf lld \
      cmake ninja-build pkg-config git curl ca-certificates python3 python3-pip \
      file xxd \
 && rm -rf /var/lib/apt/lists/*

# Bookworm only:
# - CMakeLists.txt needs CMake 3.26; bookworm has 3.25, its backports have 3.31.
#   Only the build host's tool - nothing from backports ends up in the binary.
# - GCC 12's cross driver looks for -fuse-ld=lld as arm-linux-gnueabihf-ld.lld
#   ("collect2: fatal error: cannot find 'ld'"); trixie's GCC 14 finds plain ld.lld.
# - bookworm's libzip-targets.cmake hard-errors unless /usr/bin/zipcmp & co exist
#   (zipcmp, zipmerge, ziptool); nothing from that package is linked.
RUN if [ "$DEBIAN" = bookworm ]; then \
      echo 'deb http://deb.debian.org/debian bookworm-backports main' >/etc/apt/sources.list.d/backports.list \
      && apt-get update && apt-get install -y --no-install-recommends -t bookworm-backports cmake \
      && apt-get install -y --no-install-recommends zipcmp zipmerge ziptool \
      && rm -rf /var/lib/apt/lists/* \
      && ln -s ld.lld /usr/bin/arm-linux-gnueabihf-ld.lld; \
    fi

# Target-architecture dependencies. These mirror .github/workflows/apt-deps.txt,
# minus libglew-dev (Windows/macOS only - the Linux CMake path never links GLEW).
RUN apt-get update && apt-get install -y --no-install-recommends \
      libsdl2-dev:armhf \
      libpng-dev:armhf \
      libzip-dev:armhf \
      zlib1g-dev:armhf \
      libbz2-dev:armhf \
      libtinyxml2-dev:armhf \
      libspdlog-dev:armhf \
      libogg-dev:armhf \
      libopus-dev:armhf \
      libopusfile-dev:armhf \
      libvorbis-dev:armhf \
      libx11-dev:armhf \
      libgl-dev:armhf \
      libopengl-dev:armhf \
      libglx-dev:armhf \
      libgles-dev:armhf \
      libegl-dev:armhf \
      libusb-1.0-0-dev:armhf \
      nlohmann-json3-dev \
 && rm -rf /var/lib/apt/lists/*

# CMake/Utils.cmake:235-248 shells out to lsb_release on the *build host* for
# CPack package naming, and hard-errors if it is missing.
RUN apt-get update && apt-get install -y --no-install-recommends lsb-release \
 && rm -rf /var/lib/apt/lists/*

# DBP packaging (package-dbp.sh): squashfs image + appended metadata zip.
RUN apt-get update && apt-get install -y --no-install-recommends squashfs-tools zip \
 && rm -rf /var/lib/apt/lists/*

# pkg-config must look in the armhf multiarch path, not the host's.
ENV PKG_CONFIG_LIBDIR=/usr/lib/arm-linux-gnueabihf/pkgconfig:/usr/share/pkgconfig
ENV PKG_CONFIG_PATH=

WORKDIR /src
