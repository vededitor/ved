# SPDX-License-Identifier: GPL-3.0-or-later
"""Offline CLI test using real Cargo and unzip with an isolated home."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib
import zipfile


def test_cli(binary, base):
    root = base / "workspace with spaces"
    root.mkdir()
    home = base / "home"
    config = home / ".cargo/config.toml"
    config.parent.mkdir(parents=True)
    manifest = root / "Cargo.toml"
    manifest.write_text('[workspace]\nmembers = []\n[patch.crates-io]\n'
                        'webrtc-sys = { git = "https://example.test/sdk", rev = "fixture" }\n')
    ignore = root / ".gitignore"
    ignore.write_text("target/")
    curl = base / "curl"
    curl.write_text("""#!/bin/sh
set -eu
case "$1" in
    -fsSL)
        test "$2" = https://raw.githubusercontent.com/zed-industries/livekit-rust-sdks/fixture/webrtc-sys/build/src/lib.rs
        echo 'pub const WEBRTC_TAG: &str = "webrtc-test";' ;;
    -fL)
        test "$7" = https://github.com/zed-industries/livekit-rust-sdks/releases/download/webrtc-test/webrtc-linux-x64-release.zip
        echo download >> requests
        cp fixture.zip "$6" ;;
    *) exit 1 ;;
esac
""")
    curl.chmod(0o755)
    env = dict(os.environ, HOME=str(home), USERPROFILE=str(home), CARGO_HOME=str(config.parent),
               PATH=str(base) + os.pathsep + os.environ["PATH"])
    env.setdefault("RUSTUP_HOME", str(Path.home() / ".rustup"))

    def run(*args, success=True):
        result = subprocess.run([binary, "--triple=linux-x64-release", *args],
                                env=env, cwd=root, capture_output=True, text=True, timeout=30)
        assert (result.returncode == 0 if success else result.returncode == 1), result.stderr
        return result.stderr

    archive = root / "fixture.zip"
    with zipfile.ZipFile(archive, "w") as z:
        z.writestr("linux-x64-release/lib/test", "installed")
    target = root / ".webrtc-sys/webrtc-test/linux-x64-release"
    marker = target / "lib/test"
    run("--no-cargo-config")
    assert not config.exists() and marker.read_text() == "installed"
    config.write_text('[env]\nOTHER = "keep"\nLK_CUSTOM_WEBRTC = "old#path" # keep\n[build]\njobs = 2\n')
    run()
    assert (root / "requests").read_text().splitlines() == ["download"]
    assert "# keep" in config.read_text()
    assert tomllib.loads(config.read_text()) == {
        "env": {"LK_CUSTOM_WEBRTC": target.resolve().as_posix(), "OTHER": "keep"}, "build": {"jobs": 2}}
    marker.write_text("stale")
    run("--force")
    assert marker.read_text() == "installed"
    assert ignore.read_text() == "target/\n.webrtc-sys/\n"
    archive.write_bytes(b"broken")
    assert "unzip" in run("--force", success=False)
    assert marker.read_text() == "installed"
    archive.unlink()
    assert "curl" in run("--force", success=False)
    assert marker.read_text() == "installed"
    config.write_text('env = "invalid"\n')
    assert "not a table" in run(success=False)
    assert config.read_text() == 'env = "invalid"\n'
    config.unlink()
    run()
    assert tomllib.loads(config.read_text())["env"]["LK_CUSTOM_WEBRTC"] == target.resolve().as_posix()


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as directory:
        test_cli(Path(sys.argv[1]).resolve(), Path(directory).resolve())
    print("WebRTC setup CLI passed")
