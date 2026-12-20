# Patched transmission-daemon (async move backport, branch async-move-4.1.5)
# dropped into the exact linuxserver image the live container runs.
#
# Build context: this directory, after ./prepare-source.sh has written
# transmission-src.tar (HEAD of the branch plus every submodule, recursively).
#
#   ./prepare-source.sh
#   docker build -t local/transmission-asyncmove:4.1.5-1 .

# lscr.io/linuxserver/transmission:4.1.5-r0-ls376, built 2026-12-16, Alpine edge:
# the linux/arm64 manifest of index sha256:1e4550fd5a2ad828a77b80f7ebdebf1d28d1b442f6047a9dd4c307e4a3666a2a
# (amd64 manifest: sha256:cc963f9c6dc1f737277ea2e73ad76c21f0ff4ca1674dc183571b93b6e9e4a071).
ARG BASE=lscr.io/linuxserver/transmission@sha256:63cb095d7ebacc31c682a1b693261a0365a57143b03df205120b14ba4976a82e

# ---------------------------------------------------------------------------
# builder: the same image, so musl, libstdc++, curl, libevent, libdeflate,
# libpsl and miniupnpc are the versions the binary will run against.
# ---------------------------------------------------------------------------
FROM ${BASE} AS builder

# makedepends from aports community/transmission APKBUILD (pkgver 4.1.5-r0),
# minus the GTK/Qt toolkits, plus build-base (abuild always installs it; clang
# needs gcc's libgcc_s.so link) and abuild for its default CFLAGS/LDFLAGS.
RUN apk add --no-cache \
      abuild build-base clang cmake curl-dev gettext-dev libdeflate-dev libevent-dev \
      libpsl-dev linux-headers lld llvm miniupnpc-dev openssl-dev samurai

COPY transmission-src.tar /tmp/
RUN mkdir /src && tar -xf /tmp/transmission-src.tar -C /src && rm /tmp/transmission-src.tar
WORKDIR /src

# 4.1.5's CMakeLists.txt takes the revision from $GIT_COMMIT only when
# $JENKINS_URL is also set (there is no .git in this tree, so otherwise it
# would fall back to "0"). It keeps the first 10 characters, which for the
# 4.1.5 tag is 004527f8d1: the same "(004527f8d1)" stock prints.
ENV JENKINS_URL=local \
    GIT_COMMIT=004527f8d1e96dd853a041fa56a88f699201ed79 \
    CMAKE_POLICY_VERSION_MINIMUM=3.5

# Flags as in the APKBUILD's build(): abuild's default CFLAGS/CXXFLAGS/LDFLAGS
# (/usr/share/abuild/default.conf; /etc/abuild.conf is only comments),
# then clang, -flto -O2 -DNDEBUG and lld. Only the daemon is enabled.
RUN set -e; . /usr/share/abuild/default.conf; \
    export LDFLAGS="$LDFLAGS -fuse-ld=lld"; \
    CC=clang CXX=clang++ \
    CXXFLAGS="$CXXFLAGS -flto -O2 -DNDEBUG" \
    CFLAGS="$CFLAGS -flto -O2 -DNDEBUG" \
    cmake -B build -G Ninja \
      -DCMAKE_INSTALL_PREFIX=/usr \
      -DCMAKE_INSTALL_LIBDIR=lib \
      -DCMAKE_BUILD_TYPE=None \
      -DBUILD_SHARED_LIBS=OFF \
      -DENABLE_DEPRECATED=ON \
      -DENABLE_DAEMON=ON \
      -DENABLE_CLI=OFF \
      -DENABLE_GTK=OFF \
      -DENABLE_QT=OFF \
      -DENABLE_MAC=OFF \
      -DENABLE_UTILS=OFF \
      -DENABLE_UTP=ON \
      -DENABLE_NLS=ON \
      -DENABLE_TESTS=OFF \
      -DINSTALL_LIB=OFF \
      -DRUN_CLANG_TIDY=OFF \
      -DREBUILD_WEB=OFF \
      -DUSE_SYSTEM_DEFLATE=ON \
      -DUSE_SYSTEM_EVENT2=ON \
      -DUSE_SYSTEM_MINIUPNPC=ON \
      -DUSE_SYSTEM_PSL=ON \
      -DWITH_CRYPTO=openssl \
      -DWITH_SYSTEMD=OFF \
    && grep -E 'LONG_VERSION_STRING|PEERID_PREFIX|USERAGENT_PREFIX' build/libtransmission/version.h \
    && cmake --build build --target transmission-daemon \
    && strip build/daemon/transmission-daemon

# ---------------------------------------------------------------------------
# final: the live image byte-for-byte, with only the daemon binary replaced.
# ---------------------------------------------------------------------------
FROM ${BASE}
# re-declared so the label below can name the base it was built on
ARG BASE
COPY --from=builder --chown=root:root \
     /src/build/daemon/transmission-daemon /usr/bin/transmission-daemon
LABEL org.jcarin.asyncmove.source="transmission branch async-move-4.1.5" \
      org.jcarin.asyncmove.base="${BASE}"
