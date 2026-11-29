# Validation

The final source was compiled on 2026-11-29 using **V 0.5.2 7fc0a72**, pinned at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`.

## Ownership compilation

The following commands completed successfully (exit status 0):

```sh
v -ownership -enable-globals -check -shared acpthread
v -ownership -enable-globals -shared -o build/libacpthread.so acpthread
v -ownership -enable-globals -o build/zed_acp_thread .
```

These are the commands in `scripts/build.sh`. The final build emitted no compiler diagnostics. The shared-library build covers the module, including entry points not called by the example executable. The translation contains no `unsafe` blocks.

## Example execution

`./build/zed_acp_thread` completed successfully (exit status 0), producing:

```text
## User

Show the translated thread model.

## Assistant

The transcript, streaming text, metadata, plans, permissions and tool-call state are V code.


External GUI, protocol transport, project persistence and terminal backends require adapters.
```

## Source coverage

`python3 scripts/check_translation.py` completed successfully and reported:

```text
431 production function mappings present; 4 test helpers excluded.
```

The [translation map](translation_map.json) maps all 431 production functions to V declarations or the documented equivalent representation. This check verifies symbol coverage, not behavioral equivalence. The [comment inventory](comment_preservation.json) accounts for all 301 original comment lines in the production prefix, including wording adaptations for V names and syntax.

The upstream repository is a depth-one checkout at `1ee5d079e0c70319134f3579db345be210b808bb`. Test files were excluded from source selection. The selected file's inline test module and four test-only helpers were omitted. No upstream test suite was ported or run.

## Integration limits

The port's asynchronous host calls, GUI operations, Markdown renderer, protocol transport, project persistence, and terminal processes require external adapters. The support files declare these boundaries explicitly. The successful build and example execution do not establish full equivalence to Zed's runtime.
