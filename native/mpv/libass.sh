#!/bin/bash
# Replaces buildscripts/scripts/libass.sh of the mpv-android wrapper. The configure
# flags are the wrapper's own; only the threading defines are added.
set -eo pipefail

. ../../include/path.sh

if [[ "$1" != build ]]; then
    echo 'Only clean builds are supported.' >&2
    exit 1
fi

export CPPFLAGS="${CPPFLAGS:+$CPPFLAGS }-DASS_EVENT_THREADS"

# Render threads can only load fonts in parallel when Fontconfig has atomic refcounts.
fontconfig_config="../fontconfig/_build$ndk_suffix/meson-config.h"
if ! grep -qE '^#define HAVE_(STDATOMIC|INTEL_ATOMIC)_PRIMITIVES 1$' "$fontconfig_config" ||
    grep -qE '^\s*#\s*define\s+FC_NO_MT\b' "$fontconfig_config"; then
    echo 'Fontconfig was built without atomic reference counts.' >&2
    exit 1
fi
export CPPFLAGS="$CPPFLAGS -DASS_FONTCONFIG_ATOMIC_REFS=1"

./autogen.sh

asm_args=(--enable-asm)
if [[ "$ndk_triple" == arm-* ]]; then asm_args=(); fi

mkdir -p "_build$ndk_suffix"
cd "_build$ndk_suffix"
../configure \
    --host="$ndk_triple" --with-pic "${asm_args[@]}" \
    --enable-static --disable-shared \
    --enable-libunibreak --enable-fontconfig

make -j"$cores"
make DESTDIR="$prefix_dir" install
