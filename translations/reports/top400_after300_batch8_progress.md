# Translation progress before after-300 batch eight

Rust: `1ee5d079e0c70319134f3579db345be210b808bb`. V: `fe5516033422535c1bac22f6ef7864b0cd203ebb`.

## Source volume

| Scope | Files | Physical lines | Code estimate | Comment-only estimate | Blank estimate |
|---|---:|---:|---:|---:|---:|
| All tracked Rust | 2,073 | 1,887,166 | 1,638,960 | 80,008 | 168,198 |
| Rust after test/fixture/support/generated path filter | 1,921 | 1,592,589 | 1,381,178 | 71,236 | 140,175 |
| All tracked V | 3,466 | 1,042,907 | 843,573 | 90,804 | 108,530 |
| V: production and adapters | 2,695 | 779,752 | 684,081 | 28,087 | 67,584 |
| V: tests | 375 | 167,227 | 152,433 | 776 | 14,018 |
| V: comment archives | 299 | 88,605 | 538 | 61,767 | 26,300 |
| V: examples | 97 | 7,323 | 6,521 | 174 | 628 |

Physical counts are exact committed Git-blob line counts. Code/comment/blank partitions are lexical estimates: blank original lines remain blank, nonblank lines containing any non-comment text count as code, and remaining lines count as comment-only. Mixed code/comment lines count as code; strings remain code. The JSON documents the scanners and exact category rules.

Tracked V text fixtures/probes (`.v.txt`) are excluded from `.v` totals: 908 files. These include ownership checks, compiler probes, and other behavioral fixtures.

## Published primary-source coverage

| Scope | Covered Rust files | File share | Full-file Rust line share | Inline-test-excluded line share |
|---|---:|---:|---:|---:|
| top400 | 326 / 400 | 81.50% | 1,050,781 / 1,163,345 (90.32%) | 87.46% |
| ranks1 to300 | 245 / 300 | 81.67% | 958,255 / 1,048,752 (91.37%) | 88.39% |
| ranks301 to400 | 81 / 100 | 81.00% | 92,526 / 114,593 (80.74%) | 80.01% |
| whole project | 326 / 2073 | 15.73% | 1,050,781 / 1,887,166 (55.68%) | 47.49% |
| production path filter approximation | 326 / 1921 | 16.97% | 1,050,781 / 1,592,589 (65.98%) | 59.69% |

After the explicit Rust path filter and removal of recognized inline test modules, the approximate production scope has 1,137,979 physical lines. The code/comment estimates above retain inline tests because they describe full files.

**Direct primary maps outside top400:** zero in the accepted metadata schemas at this commit. Auxiliary translations do not establish additional completed primary-source paths.

**Remaining ranks 301–400:** 305, 315, 320, 325, 327, 330, 335, 340, 343, 346, 359, 362, 363, 365, 369, 370, 371, 375, 386 (19 files).

## Scope and interpretation

The primary ledger requires pinned source identity, production function mappings, completion evidence, and committed V production code. Duplicate maps count once; pending work and reservations are excluded. Whole-project shares apply those same accepted source paths to the complete upstream Rust tree.

Full-file line weighting includes inline tests that production translations commonly exclude. The separate inline-test metric removes only modules recognized by the existing scope scanner. Standalone test-only items, unrecognized cfg forms, and test branches can remain. The path filter and scanner are explicit approximations of production scope, not a compiler configuration.

The exact generated-path filter matches 0 files; generated content without one of those path patterns remains counted.

V production/adapters include supporting translations and compileable placeholders. Comment archives are separated by the filename rule `comments.v` / `*_comments.v`. V line count divided by Rust line count is not presented as completion. These metrics do not establish functional editor readiness or revalidate historical translations.

## Reproduce

```sh
python3 scripts/measure_translation_progress.py ../zed-source \
  --target-revision fe5516033422535c1bac22f6ef7864b0cd203ebb \
  --title 'Translation progress before after-300 batch eight' \
  --output docs/top400_after300_batch8_progress.json \
  --markdown docs/top400_after300_batch8_progress.md
```
