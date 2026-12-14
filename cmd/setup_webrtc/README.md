# Set up WebRTC

Build from the zed.v repository root using the managed compiler.

```sh
build/toolchain/v/v -ownership -gc none -o build/setup_webrtc cmd/setup_webrtc
python3 scripts/test_setup_webrtc.py build/setup_webrtc
```

The offline test uses a temporary home, a Cargo workspace and a local zip.
The CLI needs Cargo, curl, unzip and Python 3.11 or newer for TOML support.

Run the compiled binary from a Zed Cargo workspace with an existing
`.gitignore` and a pinned `webrtc-sys` entry in `[patch.crates-io]`.
It resolves the release tag online, caches the host archive contents under
`.webrtc-sys/<tag>/<triple>` and adds `.webrtc-sys/` to the workspace
`.gitignore`.

By default it sets `LK_CUSTOM_WEBRTC` in `~/.cargo/config.toml`, affecting
other Cargo workspaces. Use `--no-cargo-config` to skip that edit and
set the printed path yourself. Use `--triple mac-arm64-release` to override
host detection or `--force` to replace a cached installation.
