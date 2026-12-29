# mpv for Nuvio, with the mpvNova libass fork

Builds and hosts the mpv library used by [NuvioTV](https://github.com/ayyoooo23/NuvioTV). It is
[`mpv-android-lib`](https://github.com/abdallahmehiz/mpv-android) 0.2.2 with only
`libmpv.so` rebuilt; every other file in the AAR is byte-identical. The rebuilt `libmpv.so` contains:

- [this libass fork](https://github.com/ayyoooo23/mpvNova-libass), fixed to Performance mode and 4 render threads
- the fork's companion mpv patch, which reuses the packed subtitle image instead of uploading unchanged pixels
  again during fades, color changes and movement (since `native-mpv-0.2.2-2`)

This repository used to be a fork of the NuvioMobile app. **Do not use GitHub's "Sync fork" button**: it
would bring the app's code back.

**Do not delete releases that an app still uses.** NuvioTV downloads the AAR from them on every clean build.

## Updating libass

1. Sync [`mpvNova-libass`](https://github.com/ayyoooo23/mpvNova-libass) with its upstream ("Sync fork" is fine there).
2. Here, open **Actions → Build mpv with pinned libass fork → Run workflow** and keep the defaults. This
   builds the newest `master` and publishes it as the next `native-mpv-0.2.2-N` release.
3. Copy the release name and checksum from the release notes into `app/build.gradle.kts` in NuvioTV.
4. Build NuvioTV and test playback on a device.

To build without publishing, untick **Publish**. If the build stops at `libass-mpv-defaults.patch`, the fork
changed the lines that patch edits and the patch needs updating. Also check whether mpvNova has a newer
`mpv-ass-fade-upload.patch`.

## Contents

| File in `native/mpv` | Purpose |
| --- | --- |
| `pins.json` | Exact source commits and tool versions |
| `libass-mpv-defaults.patch` | Fixes Performance mode and 4 threads in libass |
| `mpv-ass-fade-upload.patch` | The companion mpv patch, copied from [mpvNova](https://github.com/Laskco/mpvNova/tree/main/buildscripts/patches) |
| `build.sh`, `libass.sh` | Rebuild `libmpv.so` for one architecture |
| `package.py` | Puts the four `libmpv.so` files in the AAR and checks nothing else changed |
| `resolve.sh`, `pin-libass.sh` | Pick the libass commit and release name for a build |

Each release includes a `provenance.json` with the exact commits and checksums it was built from.

The settings are compiled in rather than read from the `LIBASS_*` environment variables, because those are
shared by the whole app and ExoPlayer's own libass reads them too.
