# Project progress after ten top800 ownership translations

Rust: `1ee5d079e0c70319134f3579db345be210b808bb`. V: `722d11b05cf0dd6c7c10f12d30dd044e874a767f`.

## Source volume

| Scope | Files | Physical lines | Code estimate | Comment-only estimate | Blank estimate |
|---|---:|---:|---:|---:|---:|
| All tracked Rust | 2,073 | 1,887,166 | 1,638,960 | 80,008 | 168,198 |
| Rust after test/fixture/support/generated path filter | 1,921 | 1,592,589 | 1,381,178 | 71,236 | 140,175 |
| All tracked V | 3,818 | 1,151,715 | 934,081 | 98,461 | 119,173 |
| V: production and adapters | 2,953 | 851,778 | 747,123 | 30,333 | 74,322 |
| V: tests | 436 | 197,030 | 179,384 | 851 | 16,795 |
| V: comment archives | 327 | 95,034 | 566 | 67,088 | 27,380 |
| V: examples | 102 | 7,873 | 7,008 | 189 | 676 |

Physical counts are exact committed Git-blob line counts. Code/comment/blank partitions are lexical estimates: blank original lines remain blank, nonblank lines containing any non-comment text count as code, and remaining lines count as comment-only. Mixed code/comment lines count as code; strings remain code. The JSON documents the scanners and exact category rules.

Tracked V text fixtures/probes (`.v.txt`) are excluded from `.v` totals: 1,119 files. These include ownership checks, compiler probes, and other behavioral fixtures.

## Published primary-source coverage

| Scope | Covered Rust files | File share | Full-file Rust line share | Inline-test-excluded line share |
|---|---:|---:|---:|---:|
| top400 | 374 / 400 | 93.50% | 1,116,001 / 1,163,345 (95.93%) | 94.81% |
| ranks1 to300 | 274 / 300 | 91.33% | 1,001,408 / 1,048,752 (95.49%) | 94.15% |
| ranks301 to400 | 100 / 100 | 100.00% | 114,593 / 114,593 (100.00%) | 100.00% |
| top800 | 384 / 800 | 48.00% | 1,121,492 / 1,420,995 (78.92%) | 74.94% |
| ranks401 to800 | 10 / 400 | 2.50% | 5,491 / 257,650 (2.13%) | 0.65% |
| whole project | 384 / 2073 | 18.52% | 1,121,492 / 1,887,166 (59.43%) | 51.57% |
| production path filter approximation | 384 / 1921 | 19.99% | 1,121,492 / 1,592,589 (70.42%) | 64.83% |

After the explicit Rust path filter and removal of recognized inline test modules, the approximate production scope has 1,137,979 physical lines. The code/comment estimates above retain inline tests because they describe full files.

**Direct primary maps outside top800:** zero in the accepted metadata schemas at this commit. Auxiliary translations do not establish additional completed primary-source paths.

**Remaining ranks 301–400:**  (0 files).

## Scope and interpretation

The primary ledger requires pinned source identity, production function mappings, completion evidence, and committed V production code. Duplicate maps count once; pending work and reservations are excluded. Whole-project shares apply those same accepted source paths to the complete upstream Rust tree.

Full-file line weighting includes inline tests that production translations commonly exclude. The separate inline-test metric removes only modules recognized by the existing scope scanner. Standalone test-only items, unrecognized cfg forms, and test branches can remain. The path filter and scanner are explicit approximations of production scope, not a compiler configuration.

The exact generated-path filter matches 0 files; generated content without one of those path patterns remains counted.

V production/adapters include supporting translations and compileable placeholders. Comment archives are separated by the filename rule `comments.v` / `*_comments.v`. V line count divided by Rust line count is not presented as completion. These metrics do not establish functional editor readiness or revalidate historical translations.

## Reproduce

```sh
python3 scripts/measure_translation_progress.py ../zed-source \
  --ranking-limit 800 \
  --target-revision 722d11b05cf0dd6c7c10f12d30dd044e874a767f \
  --title 'Project progress after ten top800 ownership translations' \
  --output docs/top800_after400_batch1_progress_after.json \
  --markdown docs/top800_after400_batch1_progress_after.md
```
