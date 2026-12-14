# GPUI Apple shader build

Build the CLI on macOS with the managed V compiler. Install cbindgen 0.28.0
on PATH for header generation. The integration test supplies its own xcrun.

```sh
build/toolchain/v/v -ownership -gc none -o build/gpui_apple_build cmd/gpui_apple_build
python3 scripts/test_gpui_apple_build.py build/gpui_apple_build
```

Set `CARGO_MANIFEST_DIR` to the absolute path of Zed's `crates/gpui_apple`
and `OUT_DIR` to an existing, separate build directory. The CLI reads the
sibling `gpui` sources and writes `scene.h` to that output directory.

Set `CARGO_FEATURE_RUNTIME_SHADERS=1` for `stitched_shaders.metal`.
Leave it unset to generate `shaders.metallib` with Xcode's Metal tools.
For that mode supply Cargo's `CARGO_CFG_TARGET_OS` and
`CARGO_CFG_TARGET_ENV` variables. For iOS use `sim` for a simulator
and an empty string for a device. Only macOS uses the SDKROOT override.
