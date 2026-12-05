# Translation progress after completing ranks 301–400

Rust: `1ee5d079e0c70319134f3579db345be210b808bb`. V: `bbf9658f7c78ddc14c59f63f06078fc0b5e773c4`.

## Source volume

| Scope | Files | Physical lines | Code estimate | Comment-only estimate | Blank estimate |
|---|---:|---:|---:|---:|---:|
| All tracked Rust | 2,073 | 1,887,166 | 1,638,960 | 80,008 | 168,198 |
| Rust after test/fixture/support/generated path filter | 1,921 | 1,592,589 | 1,381,178 | 71,236 | 140,175 |
| All tracked V | 3,723 | 1,126,386 | 913,124 | 96,279 | 116,983 |
| V: production and adapters | 2,888 | 833,262 | 730,868 | 29,743 | 72,651 |
| V: tests | 416 | 191,969 | 174,832 | 838 | 16,299 |
| V: comment archives | 318 | 93,440 | 557 | 65,512 | 27,371 |
| V: examples | 101 | 7,715 | 6,867 | 186 | 662 |

Physical counts are exact committed Git-blob line counts. Code/comment/blank partitions are lexical estimates: blank original lines remain blank, nonblank lines containing any non-comment text count as code, and remaining lines count as comment-only. Mixed code/comment lines count as code; strings remain code. The JSON documents the scanners and exact category rules.

Tracked V text fixtures/probes (`.v.txt`) are excluded from `.v` totals: 1,057 files. These include ownership checks, compiler probes, and other behavioral fixtures.

## Published primary-source coverage

| Scope | Covered Rust files | File share | Full-file Rust line share | Inline-test-excluded line share |
|---|---:|---:|---:|---:|
| top400 | 364 / 400 | 91.00% | 1,100,754 / 1,163,345 (94.62%) | 92.92% |
| ranks1 to300 | 264 / 300 | 88.00% | 986,161 / 1,048,752 (94.03%) | 92.03% |
| ranks301 to400 | 100 / 100 | 100.00% | 114,593 / 114,593 (100.00%) | 100.00% |
| whole project | 364 / 2073 | 17.56% | 1,100,754 / 1,887,166 (58.33%) | 50.45% |
| production path filter approximation | 364 / 1921 | 18.95% | 1,100,754 / 1,592,589 (69.12%) | 63.42% |

After the explicit Rust path filter and removal of recognized inline test modules, the approximate production scope has 1,137,979 physical lines. The code/comment estimates above retain inline tests because they describe full files.

**Direct primary maps outside top400:** zero in the accepted metadata schemas at this commit. Auxiliary translations do not establish additional completed primary-source paths.

**Remaining ranks 301–400:**  (0 files).

## Scope and interpretation

The primary ledger requires pinned source identity, production function mappings, completion evidence, and committed V production code. Duplicate maps count once; pending work and reservations are excluded. Whole-project shares apply those same accepted source paths to the complete upstream Rust tree.

Full-file line weighting includes inline tests that production translations commonly exclude. The separate inline-test metric removes only modules recognized by the existing scope scanner. Standalone test-only items, unrecognized cfg forms, and test branches can remain. The path filter and scanner are explicit approximations of production scope, not a compiler configuration.

The exact generated-path filter matches 0 files; generated content without one of those path patterns remains counted.

V production/adapters include supporting translations and compileable placeholders. Comment archives are separated by the filename rule `comments.v` / `*_comments.v`. V line count divided by Rust line count is not presented as completion. These metrics do not establish functional editor readiness or revalidate historical translations.

## Reproduce

```sh
python3 scripts/measure_translation_progress.py ../zed-source \
  --target-revision bbf9658f7c78ddc14c59f63f06078fc0b5e773c4 \
  --title 'Translation progress after completing ranks 301–400' \
  --output docs/top400_after300_batch9_progress_after.json \
  --markdown docs/top400_after300_batch9_progress_after.md
```
