# Repository architecture

The desktop entry point is `cmd/editor`. The combined console demonstration
is `cmd/native_demo`. Both build with ownership checking, using the compiler
policy in [AGENTS.md](../AGENTS.md).

| Directory | Contents |
| --- | --- |
| `modules/` | V application modules grouped by subsystem |
| `cmd/` | Executable entry points |
| `assets/` | Shared fonts, icons and their notices |
| `tests/` | Cross-module ownership, desktop and integration checks |
| `examples/` | Standalone demonstrations and translation batch examples |
| `tooling/` | Translated development and release utilities |
| `scripts/` | Build, validation and provenance tools |
| `translations/` | Upstream source records, rankings and historical validation |
| `docs/` | Current application and build documentation |
| `LICENSES/` | Third-party licenses |
| `.github/` | CI workflows |

Module directories keep their existing leaf names. Import the full namespace,
for example `import modules.gpui.gpuiapp`,
`import modules.text.textbuffer`, and
`import modules.platform.linux.wayland.waylandclient`.

The application layer composes editor, workspace and other user-facing
features. Features use project, language, storage and network services. The
text engine, translated GPUI, runtime and platform integration build on
foundation modules and upstream V. GPUI owns entity lifetimes, the runtime
owns task and cancellation lifetimes, text owns persistent snapshots, and
platform modules own native resource cleanup.

Component tests sit beside their V code. Cross-module suites live under
`tests/ownership/`, `tests/integration/`, and `tests/desktop/`. Run
`make check-layout` to check the root structure and local imports.

## Source provenance

The [relocation manifest](../translations/manifest.json) lists each moved
module, the upstream Rust source evidence available for its classification,
and individual relocations for assets, records, tests and the console entry
point. Historical records keep their original contents, including old paths,
hashes and compiler results. The path tool resolves historical paths from
the repository root.

```sh
python3 scripts/repository_layout.py gpuiapp
python3 scripts/repository_layout.py docs/acpauthstatus_translation.json
```

New records should use current V paths. Record the upstream revision,
function mappings, ownership adaptations and validation status. Ownership
checks write fresh reports under `build/`. The
[upstream index](../translations/upstream.json) points to the preserved
rankings and per-source records.

See the [relocation validation record](../translations/validation/repository_relocation.md)
for the compiler revision and before-and-after results.
