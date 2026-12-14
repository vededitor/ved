# Tenth source validation

Validated on **2026-11-29**. No tests were written, translated, or run.

## Source and coverage

The translated source is `crates/settings_ui/src/page_data.rs` at Zed revision `1ee5d079e0c70319134f3579db345be210b808bb`, from the existing depth-one checkout. It is rank 10 in `top50.txt`: **544,887 bytes and 11,892 lines**. The production prefix ends at line **11,847** and occupies **543,049 bytes**. The trailing test module at lines 11,848–11,892 is excluded.

The new `settingspage` module contains **32 V files**. Its source inventory and translation records account for:

| Production entry | Count |
| --- | ---: |
| Named functions | 124 |
| Concatenation macro | 1 |
| Default constants | 6 |
| Setting declarations | 481 |
| Dynamic groups | 14 |
| Subpage literals | 9 |
| Action links | 2 |
| Section headers | 97 |
| Anonymous closures | 1,178 |
| Original comments | 24 |

`python3 scripts/check_translation.py` passed all nine translated source inventories, including the 124 settings functions and all 24 settings comments. `python3 scripts/check_page_data.py ../zed-upstream/crates/settings_ui/src/page_data.rs .` passed with zero errors. The latter compares actual V settings and links with the Rust titles, descriptions, JSON paths, file masks, metadata, organization override presence, original `.unimplemented()` flags, storage lenses, callback mappings, header order, and dynamic field groups. It reads the pinned external enum declarations to verify discriminator order. These are static source/declaration audits, not behavioral tests or a proof of runtime equivalence.

See [provenance](page_data_upstream.json), [named functions and macro](page_data_translation_map.json), [items and closures](page_data_items.json), and [comment preservation](page_data_comment_preservation.json). The four field audit files retain the correspondence between source callbacks, generic V lenses, and handwritten callback symbols.

## Ownership compilation

The compiler base is **V 0.5.2**, revision `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`. The new module built as a native shared library with the unpatched compiler and with the final allocator-patched compiler. The complete executable importing all eight modules also built successfully with the final compiler.

Final build commands, where `v_ownership` is the explicitly bootstrapped compiler described below:

```sh
v_ownership -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -shared -o build/libsettingspage.so settingspage

v_ownership -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -o build/zed_acp_thread .

./build/zed_acp_thread
```

Both native builds and example execution completed with **exit status 0**. The settings library emitted no diagnostics. The combined build emitted existing notices about shared mutable handles, shadowed names, and unused callback parameters/helpers in older modules, with no errors. No ownership checks were removed; the `settingspage` module contains no `unsafe` blocks and its catalogue entry point rejects compilation without ownership mode.

Readers borrow through references, writers use `mut`, and replacement values and retained snapshots are owned. An existing nested map child is cloned before recursive mutation and reinsertion. Optional handles are read through borrowed helpers before mutable window callbacks. This retains the original values while satisfying ownership checking.

## Pinned compiler allocator fix

The first combined build crashed inside `ownership_collect_synthetic_drop_types`, while `VMapData.reserve_metas` grew the map of visited AST nodes. The automatic ownership compiler is built with `-prealloc`. At this revision, `v_realloc` in that mode copies the requested new allocation size from the old, smaller allocation. `reserve_metas` immediately clears that copied metadata and rebuilds it from dense entries, making the copy unnecessary as well as unsafe.

An initial direct bootstrap still enabled preallocation implicitly. A second bootstrap with explicit `-no-prealloc` was verified to use ordinary `realloc`, but its combined build was terminated with exit 137 in this workspace. The final solution keeps preallocation and applies a minimal allocator patch: [v-prealloc-map-rehash.patch](../scripts/toolchain/v-prealloc-map-rehash.patch), SHA-256 `fe331569a25bb7a316fe4feea0ed5b33d8f2a2eaa6f4f5e223dcc498f79c2ba5`.

The patch changes only `vlib/builtin/map_d_v3_backend.v`, with five insertions and four deletions. It allocates fresh zeroed metadata, releases the old metadata, and preserves the existing dense-entry rebuild loop. It does not change ownership analysis, drop collection, map keys or values, or any translated application logic.

From the pinned V checkout:

```sh
git apply --unidiff-zero /absolute/path/to/zed.v/scripts/toolchain/v-prealloc-map-rehash.patch
./v -d ownership -gc none -prealloc -nocache -no-parallel \
  -o v_ownership cmd/v
```

Bootstrap completed with exit status 0. Generated C and binary inspection confirmed that `reserve_metas` calls zeroed allocation and release directly, that the preallocated arena remains enabled, and that ownership support is compiled in. The final local compiler binary had SHA-256 `26551fe81c5ca47b971a8530c63f34ff5b3e1aabfde1aa30ec41f7c33cdd396b`. Its base revision and patch are recorded separately so the unmodified version string is not mistaken for an unmodified compiler build.

The allocation flags above apply to the compiler process. Every target build retains `-ownership`. The original compilers were preserved. The only V compiler source modification is the recorded map metadata patch; the Zed Rust checkout was not modified.

## Example and source review

The combined example now starts with:

```text
Settings catalogue: 15 pages; language pages: 2
```

The two language names come from the example's supplied Rust/V registry snapshot. The executable then completes the existing ACP, conversation, ThreadView, workspace, LSP, Git panel, AgentPanel, and editor-element examples. Their existing output is preserved. The settings example constructs the complete catalogue; it does not open native windows, configure providers, change user settings, or start audio playback.

Independent source reviews covered all four source partitions and their specialized callbacks. Reviewed behavior includes theme/icon initialization differences, system appearance conversion, custom payload retention, line-height clamping, autosave reset behavior, parent-sensitive defaults, tooltip enum ordering, shell platform defaults, Git selectors, nested audio options, deprecated sidebar field clearing, organization feedback overrides, global/language inheritance, source-specific global fields, subpage lifecycle, and keymap window removal after an update failure.

The native settings serializer, schema/widget registry, GPUI rendering, external provider pages, and native window/audio actions remain explicit host adapters. Source-local field logic executes in V. The source's existing `.unimplemented()` controls remain marked as such, with their underlying callbacks and metadata retained. See [adapter contracts](page_data_adapters.md).

`top50.txt` remains unchanged, including its prior expansion to 100 entries. The repository currently contains ranks 1–8 and 10. The existing test files and historical test records were preserved and were not run during this work.
