# Native build of the combined demonstration

The root `main.v` compiles, links and runs with ownership checking enabled.
Use the staged build when the combined V and C compiler processes exceed the
available memory:

```sh
bash scripts/build_native_demo.sh
timeout 60s ./build/zed_acp_thread
```

Without `V_COMPILER`, the build script refreshes the managed compiler through
`scripts/update_v.sh`. After a compiler refresh, an explicit path avoids a
second update:

```sh
V_COMPILER="$PWD/build/toolchain/v/v" bash scripts/build_native_demo.sh
```

Both compilation stages have a 900-second timeout. Set `NATIVE_BUILD_TIMEOUT`
to another `timeout` duration if the host needs more time. `CC` selects the C
compiler and defaults to `gcc`.

## Why the stages are separate

The first stage invokes upstream V with `-ownership -enable-globals -nocache
-no-parallel -generate-c-project`. This produces the complete C source and an
upstream-generated build command, then V exits. The second stage runs that
generated `build.sh`, which contains the exact native support sources, C flags
and linker libraries chosen by V. It does not reconstruct a linker command or
modify the compiler. The executable is copied to `build/zed_acp_thread` after
the native compiler succeeds.

Generated sources and commands remain under `build/native-demo/`. They contain
paths into the current V checkout and are intended to be built there.

## Validation on 2026-12-06

Validation used unmodified upstream **V 0.5.3 a35accb**, source revision
`a35accb759f533730a9bc88cec2f921c88437d80`. This records a result, not a compiler
pin; new builds continue to follow upstream.

The direct native V build was killed with exit 137 on this host with
both GCC and the default C backend. The following separate stages all exited
successfully:

```sh
timeout 900s env TMPDIR="$PWD/build/tmp" build/toolchain/v/v \
  -ownership -enable-globals -nocache -no-parallel -cc gcc \
  -generate-c-project "$PWD/build/build-repair/native-project" .
timeout 900s sh build/build-repair/native-project/build.sh
timeout 60s build/build-repair/native-project/zed.v
```

The generated C source was approximately 68 MiB and the linked executable
approximately 51 MiB. The run completed all root demonstration output,
including editor-core selection/render state, the editor element's paint
commands, workspace persistence, the workspace, LSP, Git and outline examples.
Production-path regressions for dismissing owned mouse-menu items and
serializing pane flexes also compiled and ran successfully on this compiler.

The checked-in native CI job uses the staged build script and runs its result
as a separate step. The ownership/check jobs remain independent.

This result proves that the combined console demonstration is a real linked
and runnable executable. Its printed pending host requests still identify
service adapters that the demonstration does not execute. It does not by
itself validate a complete graphical editor or every native backend.

## Recheck after the final upstream refresh

The complete staged build and native smoke test also passed on unmodified
**V 0.5.3 6b23024**, revision
`6b2302493e5c193ebaa5a6b1bf17cf04dd4f2447`, on 2026-12-06:

```sh
TMPDIR="$PWD/build/tmp" V_COMPILER="$PWD/build/toolchain/v/v" \
  bash scripts/build_native_demo.sh
timeout 60s ./build/zed_acp_thread
```

Both commands exited 0. The current scripts also replace an inherited missing
or inaccessible `TMPDIR` with the repository's existing `build/tmp` directory.
This does not change the compiler or generated native build recipe.

The separate [desktop editor suite](editor_app.md) passed on the same compiler,
including native document and application tests, strict ownership controls,
ASan/UBSan, actual headless rendering and CLI PNG output. Live X11 interaction
remains a separate CI result.
