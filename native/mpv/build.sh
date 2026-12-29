#!/bin/bash
# Rebuilds libmpv.so for one architecture from the sources of mpv-android-lib 0.2.2,
# with libass replaced by the pinned fork and its companion mpv patch applied.
set -euo pipefail

native_dir="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$native_dir/../.." && pwd)"
source_dir="$root/.native-mpv"
scripts_dir="$source_dir/buildscripts"
arch="${1:?architecture required: arm64, armv7l, x86 or x86_64}"
case "$arch" in
    arm64) abi=arm64-v8a ;;
    armv7l) abi=armeabi-v7a ;;
    x86|x86_64) abi="$arch" ;;
    *) echo "Unsupported architecture: $arch" >&2; exit 1 ;;
esac

pin() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$native_dir/pins.json" "$1"; }
ndk="$ANDROID_HOME/ndk/$(pin ndk_version)"
test -d "$ndk" || { echo "Missing NDK: $ndk" >&2; exit 1; }

checkout() {
    local url="$1" commit="$2" target="$3"
    git init -q "$target"
    git -C "$target" fetch -q --depth 1 "$url" "$commit"
    git -C "$target" -c advice.detachedHead=false checkout -q FETCH_HEAD
    test "$(git -C "$target" rev-parse HEAD)" = "$commit"
    git -C "$target" submodule update -q --init --recursive --depth 1
}

if [[ -e "$source_dir" ]]; then
    echo "Remove $source_dir first; only clean builds are supported." >&2
    exit 1
fi
checkout "$(pin wrapper_repository)" "$(pin wrapper_commit)" "$source_dir"
mkdir -p "$scripts_dir/deps" "$scripts_dir/sdk/bin"

# The wrapper would otherwise clone the current tip of each of these.
checkout "$(pin libass_repository)" "$(pin libass_commit)" "$scripts_dir/deps/libass"
checkout https://github.com/mpv-player/mpv "$(pin mpv_commit)" "$scripts_dir/deps/mpv"
checkout https://github.com/FFmpeg/FFmpeg "$(pin ffmpeg_commit)" "$scripts_dir/deps/ffmpeg"
checkout https://github.com/haasn/libplacebo "$(pin libplacebo_commit)" "$scripts_dir/deps/libplacebo"
checkout https://github.com/videolan/dav1d "$(pin dav1d_commit)" "$scripts_dir/deps/dav1d"

# download-deps.sh applies the wrapper's mpv patches only to its own clone.
for patch in "$scripts_dir"/patches/*.patch; do
    git -C "$scripts_dir/deps/mpv" apply "$patch"
done
git -C "$scripts_dir/deps/mpv" apply "$native_dir/mpv-ass-fade-upload.patch"
git -C "$scripts_dir/deps/libass" apply "$native_dir/libass-mpv-defaults.patch"
install -m 755 "$native_dir/libass.sh" "$scripts_dir/scripts/libass.sh"

ln -s "$ANDROID_HOME" "$scripts_dir/sdk/android-sdk-linux"
ln -s "$ndk" "$scripts_dir/sdk/android-ndk-r30"
curl --fail --silent --show-error --location --retry 3 \
    "https://raw.githubusercontent.com/FFmpeg/gas-preprocessor/$(pin gas_preprocessor_commit)/gas-preprocessor.pl" \
    -o "$scripts_dir/sdk/bin/gas-preprocessor.pl"
chmod +x "$scripts_dir/sdk/bin/gas-preprocessor.pl"

cd "$scripts_dir"
IN_CI=1 ./include/download-deps.sh
./buildall.sh --arch "$arch" mpv

out="$root/native-output/$abi"
mkdir -p "$out"
llvm="$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin"
"$llvm/llvm-strip" --strip-unneeded -o "$out/libmpv.so" "prefix/$arch/lib/libmpv.so"

"$llvm/llvm-strings" "$out/libmpv.so" > "$out/strings.txt"
if ! grep -qF 'Nuvio mpv libass: performance mode, 4 render threads' "$out/strings.txt"; then
    echo 'libmpv.so does not contain the patched libass.' >&2
    exit 1
fi
if ! grep -qF 'OSD atlas uploaded' "$out/strings.txt"; then
    echo 'libmpv.so does not contain the subtitle atlas patch.' >&2
    exit 1
fi
if grep -qE 'LIBASS_(EXPERIMENTAL_EDGES|RENDER_THREADS)' "$out/strings.txt"; then
    echo 'libmpv.so still reads the LIBASS_* environment variables.' >&2
    exit 1
fi
rm "$out/strings.txt"
