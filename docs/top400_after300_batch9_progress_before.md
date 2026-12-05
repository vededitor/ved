# Translation progress before the final nine after rank 300

Rust: `1ee5d079e0c70319134f3579db345be210b808bb`. V: `d1ec82257e94976df643368205e65feaf02e218d`.

## Source volume

| Scope | Files | Physical lines | Code estimate | Comment-only estimate | Blank estimate |
|---|---:|---:|---:|---:|---:|
| All tracked Rust | 2,073 | 1,887,166 | 1,638,960 | 80,008 | 168,198 |
| Rust after test/fixture/support/generated path filter | 1,921 | 1,592,589 | 1,381,178 | 71,236 | 140,175 |
| All tracked V | 3,621 | 1,089,118 | 881,512 | 93,625 | 113,981 |
| V: production and adapters | 2,807 | 809,069 | 708,963 | 29,230 | 70,876 |
| V: tests | 404 | 181,556 | 165,284 | 818 | 15,454 |
| V: comment archives | 310 | 90,947 | 549 | 63,394 | 27,004 |
| V: examples | 100 | 7,546 | 6,716 | 183 | 647 |

Physical counts are exact committed Git-blob line counts. Code/comment/blank partitions are lexical estimates: blank original lines remain blank, nonblank lines containing any non-comment text count as code, and remaining lines count as comment-only. Mixed code/comment lines count as code; strings remain code. The JSON documents the scanners and exact category rules.

Tracked V text fixtures/probes (`.v.txt`) are excluded from `.v` totals: 1,001 files. These include ownership checks, compiler probes, and other behavioral fixtures.

## Published primary-source coverage

| Scope | Covered Rust files | File share | Full-file Rust line share | Inline-test-excluded line share |
|---|---:|---:|---:|---:|
| top400 | 348 / 400 | 87.00% | 1,079,914 / 1,163,345 (92.83%) | 90.90% |
| ranks1 to300 | 257 / 300 | 85.67% | 975,675 / 1,048,752 (93.03%) | 90.67% |
| ranks301 to400 | 91 / 100 | 91.00% | 104,239 / 114,593 (90.96%) | 92.72% |
| whole project | 348 / 2073 | 16.79% | 1,079,914 / 1,887,166 (57.22%) | 49.36% |
| production path filter approximation | 348 / 1921 | 18.12% | 1,079,914 / 1,592,589 (67.81%) | 62.04% |

After the explicit Rust path filter and removal of recognized inline test modules, the approximate production scope has 1,137,979 physical lines. The code/comment estimates above retain inline tests because they describe full files.

**Direct primary maps outside top400:** zero in the accepted metadata schemas at this commit. Auxiliary translations do not establish additional completed primary-source paths.

**Remaining ranks 301–400:** 305, 320, 327, 343, 346, 362, 370, 371, 375 (9 files).

## Scope and interpretation

The primary ledger requires pinned source identity, production function mappings, completion evidence, and committed V production code. Duplicate maps count once; pending work and reservations are excluded. Whole-project shares apply those same accepted source paths to the complete upstream Rust tree.

Full-file line weighting includes inline tests that production translations commonly exclude. The separate inline-test metric removes only modules recognized by the existing scope scanner. Standalone test-only items, unrecognized cfg forms, and test branches can remain. The path filter and scanner are explicit approximations of production scope, not a compiler configuration.

The exact generated-path filter matches 0 files; generated content without one of those path patterns remains counted.

V production/adapters include supporting translations and compileable placeholders. Comment archives are separated by the filename rule `comments.v` / `*_comments.v`. V line count divided by Rust line count is not presented as completion. These metrics do not establish functional editor readiness or revalidate historical translations.

## Reproduce

```sh
python3 scripts/measure_translation_progress.py ../zed-source \
  --target-revision d1ec82257e94976df643368205e65feaf02e218d \
  --title 'Translation progress before the final nine after rank 300' \
  --output docs/top400_after300_batch9_progress_before.json \
  --markdown docs/top400_after300_batch9_progress_before.md
```
