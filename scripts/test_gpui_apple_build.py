# SPDX-License-Identifier: GPL-3.0-or-later
"""Run the Apple build CLI with real cbindgen and a local xcrun stand-in."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile


def check(binary, root):
    manifest = root / "gpui_apple"
    src = manifest / "src"
    gpui = root / "gpui/src"
    out = root / "output files"
    for directory in (src, gpui, out):
        directory.mkdir(parents=True)
    for name in ("scene", "geometry", "color", "window", "platform"):
        (gpui / f"{name}.rs").touch()
    (src / "metal_renderer.rs").write_text("#[repr(C)] pub struct Uniforms { pub scale: f32 }")
    (src / "shaders.metal").write_text("// shader")
    tool = root / "xcrun"
    tool.write_text("""#!/bin/sh
set -eu
test "$PWD" = "$OUT_DIR"
test "$1" = -sdk
test "$2" = "$EXPECTED_SDK"
echo "$3" >> calls
if [ "$3" = "$FAIL_AT" ]; then echo "fixture failure" >&2; exit 1; fi
case "$3" in
    metal)
        test "$4" = -gline-tables-only
        test "$5" = "$EXPECTED_MIN"
        test "$6" = -MO
        test "$7" = -c
        test "$8" = "$PWD/shaders.metal"
        test "$9" = -include
        test "${10}" = "$PWD/scene.h"
        test "${11}" = -o
        test "${12}" = "$PWD/shaders.air"
        cp "$8" "${12}" ;;
    metallib)
        test "$4" = "$PWD/shaders.air"
        test "$5" = -o
        test "$6" = "$PWD/shaders.metallib"
        cp "$4" "$6" ;;
    *) exit 1 ;;
esac
""")
    tool.chmod(0o755)
    env = dict(os.environ, PATH=str(root) + os.pathsep + os.environ["PATH"],
               CARGO_MANIFEST_DIR=str(manifest), OUT_DIR=str(out), SDKROOT="/custom SDK")

    def run(failure=None, **options):
        result = subprocess.run([binary], cwd=manifest, env=dict(env, **options),
                                capture_output=True, text=True, timeout=30)
        assert result.returncode == int(bool(failure)), result
        expected = 6 if failure == "unsupported Metal shader target" else 7
        assert result.stdout.count("cargo:rerun-if-changed=") == expected, result
        if failure:
            assert "cargo::error=" + failure in result.stdout, result
        return result.stdout

    run(CARGO_FEATURE_RUNTIME_SHADERS="1")
    header = (out / "scene.h").read_text()
    assert "SCENE_H" in header and "Uniforms" in header and "#include" not in header
    assert (out / "stitched_shaders.metal").read_text() == header + "\n// shader"
    env.pop("CARGO_FEATURE_RUNTIME_SHADERS", None)
    run("unsupported Metal shader target", CARGO_CFG_TARGET_OS="ios", CARGO_CFG_TARGET_ENV="macabi")
    calls = out / "calls"
    assert not calls.exists()
    for system, target_env, sdk, minimum in [
        ("macos", "", "/custom SDK", "-mmacosx-version-min=12.0"),
        ("ios", "", "iphoneos", "-mios-version-min=15.0"),
        ("ios", "sim", "iphonesimulator", "-mios-simulator-version-min=15.0"),
    ]:
        env.update(CARGO_CFG_TARGET_OS=system, CARGO_CFG_TARGET_ENV=target_env,
                   EXPECTED_SDK=sdk, EXPECTED_MIN=minimum)
        log = run(FAIL_AT="")
        assert "cargo:rerun-if-env-changed=DEVELOPER_DIR" in log
        assert "cargo:rerun-if-env-changed=SDKROOT" in log
        assert calls.read_text().splitlines() == ["metal", "metallib"]
        calls.unlink()
        assert not (out / "shaders.air").exists()
        assert (out / "shaders.metallib").read_text() == "// shader"
    assert "fixture failure" in run("metal shader compilation failed", FAIL_AT="metal")
    assert calls.read_text().splitlines() == ["metal"]
    assert "fixture failure" in run("metallib compilation failed", FAIL_AT="metallib")
    assert (out / "shaders.air").exists()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        check(Path(sys.argv[1]).resolve(), Path(directory).resolve())
    print("Apple shader CLI passed")
