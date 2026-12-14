# Git graph translation validation

## Source and scope

- Upstream commit: `1ee5d079e0c70319134f3579db345be210b808bb`.
- Source: `crates/git_ui/src/git_graph.rs`, rank 24.
- Complete source: 343,580 bytes, 9,133 lines; SHA-256 `85115cccded365d0cbf28773e2721bfefe055a8a544a335f0fa47c67a755f2f3`.
- Production prefix: lines 1–5,439, 213,310 bytes.
- Coverage: 151 translated production bodies; seven explicitly excluded test-only helpers; 109 preserved prefix comments.
- Macro coverage: eight action declarations, settings/action derives, four database migrations, static connection/domain registration, and both complete query statements.
- Constructor coverage: all thirty `GitGraph` source fields mapped.
- Tests: none written, translated, or run. The trailing test module at lines 5,440–9,133 is excluded.

## Completed checks

The pinned source generator completed successfully. It verifies the full source hash, inventory counts, exact ordered comments, real V declaration mappings, all constructor fields, and normalized SQL token equivalence. The shared `check_translation.check` also reported all 151 production mappings and seven excluded helpers.

The production module passed the ownership compiler with no output or diagnostics:

```text
TMPDIR=/workspace/scratch/274e2c6428f8/toolchains/tmp \
/workspace/scratch/274e2c6428f8/toolchains/v/v_settings_mapfix \
  -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -check -shared gitgraph
```

The compiler is the supplied V 0.5.2 toolchain at `7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`. Ordinary `toolchains/v/v fmt -w gitgraph` formatted all fifteen V files. The final scan found no trailing whitespace. The module has 5,243 V lines and 177,626 V bytes, including the indexed comment ledger and native adapter types.

The combined V source digest is `eee5d4ffdde032fefcac15e16351e7f1b984ab4fc880896561b340b598ef0c34`. It is computed by lexically sorting `gitgraph/*.v` and hashing each relative path, a NUL byte, its exact bytes, and another NUL byte. Individual file hashes are recorded in `git_graph_upstream.json`.

Native C compilation and the integrated executable are coordinated centrally by the root agent after freezing all parallel translations. No separate native build or native completion simulation was performed by the git graph translator.

## Existing dependency inputs

| Existing file | SHA-256 |
| --- | --- |
| `gitstore/models_types.v` | `69f35c8ce15ca244ab336372f9afccc16daca35b8b6db4c525a2f2c94f80546b` |
| `gitstore/diff_types.v` | `cb5213e6984a2b851dc36cc84030481022ee4722541acf936d1de7ea0e9527fd` |
| `gitstore/models_status.v` | `7d81ef17894148b75d2b6fc37d28db77f6c2c49e9cf471975804cb21b05eb983` |
| `gitstore/paths_primitives.v` | `83aad6b450a206fe115972fc3cd2275f91f6e65979d434767dd7797b3abd8dac` |
| `devcontainer/unicode.v` | `453a86459bbc1019786b630c09ab50bd567ab31082dc7f29afd28e3296fa1543` |

These existing modules were not modified. `git_graph_adapters.md` documents native boundary inputs, lifetime obligations, completion routing, rendering callbacks, and persistence behavior. Native integration remains dependent on a real GPUI/repository/database adapter; missing native results remain pending or report explicit adapter errors.

## Final integration result

The native shared library, the combined ownership-enabled executable and its
production example all completed with exit code 0. Source hashes were unchanged
throughout the final build. See the [batch validation](ranks_20_22_24_validation.md)
and [machine-readable build record](ranks_20_22_24_build.json), including the
combined compiler scheduling patch. No tests were run.
