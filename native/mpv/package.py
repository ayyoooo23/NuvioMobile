"""Puts the rebuilt libmpv.so files into the published AAR and checks nothing else changed."""
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import tempfile
import urllib.request
import zipfile

ABIS = ("arm64-v8a", "armeabi-v7a", "x86", "x86_64")
# Symbols that must come from the AAR's own FFmpeg and C++ runtime.
PACKAGED_SYMBOL = re.compile(r"^(av|sws_|swr_|swscale|swresample|_Z)")

root = pathlib.Path(__file__).resolve().parents[2]
output_dir = root / "native-output"
pins = json.loads((root / "native/mpv/pins.json").read_text())
base = output_dir / "mpv-android-lib-base.aar"
destination = output_dir / "mpv-android-lib-nuvio.aar"
replacements = {f"jni/{abi}/libmpv.so": output_dir / abi / "libmpv.so" for abi in ABIS}


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def readelf(path, *flags):
    return subprocess.check_output(["readelf", "--wide", *flags, str(path)], text=True)


def needed(path):
    return set(re.findall(r"\(NEEDED\).*\[(.*?)\]", readelf(path, "--dynamic")))


def load_alignments(path):
    return {line.split()[-1] for line in readelf(path, "--program-headers").splitlines()
            if line.split()[:1] == ["LOAD"]}


def symbols(path, undefined):
    """Dynamic symbol names, with their version (av_free@LIBAVUTIL_60)."""
    names = set()
    for line in readelf(path, "--dyn-syms").splitlines():
        columns = line.split()
        if len(columns) >= 8 and re.fullmatch(r"\d+:", columns[0]):
            if (columns[6] == "UND") == undefined:
                names.add(columns[7].replace("@@", "@"))
    return names


def verify(abi, libraries):
    stock, candidate = libraries / "libmpv.so", replacements[f"jni/{abi}/libmpv.so"]
    if needed(stock) != needed(candidate):
        sys.exit(f"{abi}: library dependencies changed: {needed(stock) ^ needed(candidate)}")
    if load_alignments(stock) != load_alignments(candidate):
        sys.exit(f"{abi}: page alignment changed")
    old_api, new_api = ({s for s in symbols(path, False) if s.startswith("mpv_")}
                        for path in (stock, candidate))
    if not old_api or old_api != new_api:
        sys.exit(f"{abi}: mpv client API changed: {old_api ^ new_api}")
    exports = set()
    for library in libraries.glob("*.so"):
        if library != stock:
            exports |= symbols(library, False)
    imports = {s for s in symbols(candidate, True) if PACKAGED_SYMBOL.match(s)}
    if imports - exports:
        sys.exit(f"{abi}: not provided by the packaged libraries: {sorted(imports - exports)}")


if not base.exists():
    urllib.request.urlretrieve(pins["base_aar_url"], base)
if sha256(base) != pins["base_aar_sha256"]:
    sys.exit("Base AAR does not match its pinned checksum")

with zipfile.ZipFile(base) as original:
    names = original.namelist()
    if not replacements.keys() <= set(names):
        sys.exit("The base AAR is missing libmpv.so for some ABI")
    for abi in ABIS:
        with tempfile.TemporaryDirectory() as temporary:
            libraries = pathlib.Path(temporary)
            for name in names:
                if name.startswith(f"jni/{abi}/") and name.endswith(".so"):
                    (libraries / pathlib.PurePosixPath(name).name).write_bytes(original.read(name))
            verify(abi, libraries)
    with zipfile.ZipFile(destination, "w") as output:
        for entry in original.infolist():
            replacement = replacements.get(entry.filename)
            output.writestr(entry, replacement.read_bytes() if replacement else original.read(entry))

with zipfile.ZipFile(base) as original, zipfile.ZipFile(destination) as output:
    if original.namelist() != output.namelist():
        sys.exit("AAR entries changed")
    for name in original.namelist():
        if (original.read(name) != output.read(name)) != (name in replacements):
            sys.exit(f"Unexpected AAR difference: {name}")

provenance = {
    "pins": pins,
    "aar_sha256": sha256(destination),
    "libmpv_sha256": {abi: sha256(replacements[f"jni/{abi}/libmpv.so"]) for abi in ABIS},
}
(output_dir / "provenance.json").write_text(json.dumps(provenance, indent=2) + "\n")
print(f"Only the four libmpv.so entries changed.\n{provenance['aar_sha256']}  {destination.name}")
