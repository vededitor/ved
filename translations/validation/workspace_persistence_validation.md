# Workspace persistence translation validation

## Source and scope

The source is `crates/workspace/src/persistence.rs` from Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`.

| Measurement | Value |
| --- | ---: |
| Full source | 286,225 bytes; 7,742 lines |
| Production section | Lines 1–3,044; 110,928 bytes |
| Inventoried function bodies | 93 |
| Translated production bodies | 92 |
| Excluded source-only helper | 1 |
| Preserved production comments | 97 |
| SQL migrations | 45 |
| Other `sql!` bodies | 31 |
| Production `query!` bodies | 14 |
| Total preserved production SQL bodies | 90 |
| Mapped production macro invocations | 120 |

Source SHA-256:
`13b08a61d4fe7dcdada0b7a5264c3d12c3ef53fbb61377dc647dbc013bd96f54`.

The inline test module at lines 3,045–7,742 is excluded in place with
`inventory(..., include_production_suffix=True)`. The inventory's additional
test-only query helper is excluded because its enclosing `query!` carries
`#[cfg(test)]` at source line 2,531. The generator records that source evidence
and the three `test-support` mock branches. No tests or test-only helper bodies
were translated, created, or executed.

## Static verification

The ordinary pinned V formatter formats all files in `workspacepersistence`.
The restored V 0.5.2 ownership compiler at commit `7fc0a72`, with the root's
allocator and serial generic-check patches, checks the module using:

```sh
TMPDIR=/workspace/scratch/274e2c6428f8/toolchains/tmp \
V3CACHE=/workspace/scratch/274e2c6428f8/toolchains/cache \
/workspace/scratch/274e2c6428f8/toolchains/v/v_ownership_serial \
  -ownership -enable-globals -nocache -no-parallel -message-limit 1000 \
  -check -shared workspacepersistence
```

The source recorder verifies the pinned source checksum, exact production
section, function/comment counts, source-proven exclusions, every mapped V
symbol, and the SQL strings decoded from the actual formatted V source. SQL
comments are retained in the comment ledger; the SQL executable text preserves
all remaining source tokens. The recorder writes V file hashes after formatting
and does not rewrite the SQL file during a full validation pass.

The shared translation checker verifies all 92 function mappings, the test
exclusion, all 97 comment blocks, and all 120 macro mappings. The example entry
point uses local production transformations and requires no native adapter.

## Reviewed behavior

The source-to-V review includes source query binding order and nullable column
offsets, recursive pane construction/filtering, transactional write ordering,
per-breakpoint/toolchain insertion error policy, same-location cleanup with
scratch-workspace coexistence, remote option/identity conversion, KVP enum and
alias representation, stable session ordering, timestamp precision, trust
batch boundaries, metadata early returns, discovery join ordering, fallback
identity selection, deduplication replacement rules, and deletion joins.

The adapters document the remaining native integration requirements. The parent
completed the centralized native shared-library build of `libworkspacepersistence.so`
against the frozen module: exit 0, 9.9 seconds, 595,144 KiB peak resident memory,
zero errors and warnings, and one inherited unused-parameter notice from
`workspace/open.v`. The build record verified that the frozen input closure did
not change. The combined application and production example also passed. Full commands,
input and artifact hashes, and final source-stability checks are in the
[batch build record](ranks_26_28_30_build.json). No tests were run.

The two source breakpoint-query anomalies are preserved and documented in the
SQL inventory and adapter contract. They are not counted as repaired behavior.
