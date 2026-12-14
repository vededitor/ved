# Zed source coverage at the pinned revision

Measured on **2026-12-04** at [Zed revision `1ee5d079`](https://github.com/zed-industries/zed/tree/1ee5d079e0c70319134f3579db345be210b808bb). The ranking is [top 200.txt](<../top 200.txt>), and the reproducible numerical record is [source_coverage.json](source_coverage.json).

**The first 100 ranked files contain 44.01% of eligible Rust bytes; the first 200 contain 57.87%.** These are exact full-file source-size shares. They include inline tests, comments, and blank lines. They do not measure the percentage of a working editor implemented.

## Exact full-file measurements

The ranking excludes paths with a component named `test`, `tests`, `fixture`, `fixtures`, `test_data`, or `test-data`; filename stems `test`, `tests`, or `test_support`; stems starting `test_` or `tests_`; and stems ending `_test`, `_tests`, or `_test_support`. Comparisons are lowercase. Other Rust files, including eligible benchmarks, tools, and inline tests, remain.

| Source set | Files | Bytes | Lines |
|---|---:|---:|---:|
| All tracked Rust | 2,073 | 68,135,136 | 1,887,166 |
| Ranking-eligible Rust | 1,921 | 58,262,645 | 1,592,589 |
| First 100 | 100 | 25,641,033 | 673,692 |
| First 200 | 200 | 33,718,250 | 893,450 |
| Additional ranks 101–200 | 100 | 8,077,217 | 219,758 |

| Selected files | Eligible bytes | Eligible lines | All Rust bytes | All Rust lines |
|---|---:|---:|---:|---:|
| First 100 | 44.01% | 42.30% | 37.63% | 35.70% |
| First 200 | 57.87% | 56.10% | 49.49% | 47.34% |

By file count, the first 100 are 5.21% of eligible Rust files and 4.82% of all Rust files; the first 200 are 10.41% and 9.65%, respectively. A registry with 100 translated entries has completed 100% of the original 100-entry list and 50% of the expanded 200-entry list. Those are list-completion figures, not whole-editor functionality figures.

The first 100 ranking rows are unchanged from [published target commit `2bea8a5`](https://github.com/vlang/zed.v/commit/2bea8a56b2d6a2b58017317a575e1f4fe391b22b). Rank 101 is `crates/lsp/src/lsp.rs`: **103,815 bytes / 2,725 lines**, Git blob `248c853f6208e913949f9cd01993124aab1e9074`. The generated 200-row list is byte-identical to the renamed `top 200.txt`.

## Approximate production-scope refinement

Applying the existing `source_inventory.py` inline-test-module rules consistently to every file gives the following counts. The counts are exact for the scanner's recognized spans; their interpretation as production code is approximate.

| Source set after recognized inline test modules are removed | Bytes | Lines | Eligible bytes | Eligible lines |
|---|---:|---:|---:|---:|
| Ranking-eligible Rust | 41,459,632 | 1,137,979 | 100% | 100% |
| First 100 | 15,891,107 | 417,182 | 38.33% | 36.66% |
| First 200 | 21,576,013 | 571,289 | 52.04% | 50.20% |

The scanner retains standalone test-only helpers, some test-only items and branches, and unrecognized attribute layouts. In particular, multiline attributes after `#[cfg(test)]` prevent recognition of the inline tests in rank 154, `macos_seatbelt.rs`, and rank 689, `remote_server/src/tcp.rs`. Therefore **38.33% → 52.04% is an approximate production-source share**, not a fully preprocessed Rust production-code measurement.

The measurements cover source text, including comments and blank lines. They do not measure working feature coverage, runtime equivalence, or remaining integration effort. Native adapters and dependency placeholders still require implementation and integration. This measurement does not independently revalidate all earlier ports.

## Reproduction and validation

Run from the translation repository, with the pinned upstream Git commit available locally:

```sh
python3 scripts/rank_rust_sources.py /path/to/zed \
  --revision 1ee5d079e0c70319134f3579db345be210b808bb \
  --limit 200 > "top 200.txt"
python3 scripts/measure_source_coverage.py /path/to/zed \
  --revision 1ee5d079e0c70319134f3579db345be210b808bb \
  --output docs/source_coverage.json
```

The scripts read pinned Git blobs, so a sparse checkout is sufficient when the required objects are available. The measurement script requires all Rust blobs locally and reports a clear error if one is missing; it disables automatic per-blob fetching. A normal full clone contains these objects. The ranking generator may retrieve missing blobs through Git in a partial clone.

The measurement enumerates tracked `.rs` paths, verifies blob identities, and counts bytes and `len(blob_bytes.splitlines())` per path. Repeated blobs count separately when stored at different paths. Eligible paths use the same exclusions and sort order as the ranking generator. The production-scope estimate reproduces the module-span portion of `source_inventory.py` with production suffixes and nested test guards enabled; standalone test helpers remain.

There are **2,066 distinct Rust blobs across 2,073 tracked paths**. The independent calculation matched the generated list byte for byte, with its first 100 rows unchanged. All sources scanned successfully and none required newline normalization. Spot checks against the full source inventory for SSH, WGPU, LSP, rank 154, and rank 6 matched the same scanner-defined spans.

The list SHA-256 is `8c2ced74e85be1fcec703792b6cf767e1c19ce3cbfb1c7bcc1639244a69b5765`. The JSON record identifies the source revision, denominator definitions, and measuring-script hashes.
