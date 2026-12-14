# Compiler for ranks 907–926

The repository-required `scripts/update_v.sh` refresh completed successfully.
This batch uses unmodified **V 0.5.3 17f9799**, upstream revision
`17f9799a6f57d76e4f6ae833b6c6b9787ccea889`. The managed executable SHA-256 is
`9533cd72143ed091f47cf91c92fea3a1cef416bbfece47697340ac53a9d00173`.

The upstream two-stage bootstrap built the production compiler with
`-prod -d ownership -prealloc -parallel-cc`. The refresh was retried with
`CFLAGS=-pipe` after temporary disk exhaustion. Compiler source, standard-library
source and repository updater were not patched, and no historical compiler pin
was substituted. The validation gates verify that tracked compiler files remain
unmodified and record the actual executable hash.

The checked upstream [ownership guide](https://github.com/vlang/v/blob/17f9799a6f57d76e4f6ae833b6c6b9787ccea889/doc/ownership.md)
has SHA-256 `db5bcd69739efa607f66adb97216a70691cc45383ee3c4a8ff9199f3d954e190`.
The ports use current apostrophe lifetime syntax where borrows need explicit
relationships, consuming owned values, explicit clones and Arc/Weak ownership.

Every module gate uses:

```text
-ownership -nocache -cc gcc -cflags -pipe -gc none -no-parallel -no-skip-unused -W
```

Production modules compile with `-shared`; behavior suites and imported positive
controls compile and execute. Negative controls must fail with an ownership
diagnostic. Selected resource suites and the combined program also compile and
execute with GCC AddressSanitizer and UndefinedBehaviorSanitizer. Sanitizer leak
detection is disabled; focused counters and lifetime checks verify the selected
final-release paths.

Current compiler limitations are handled in the translated source and documented
in each module's adapter guide. In particular, some generic borrowed aggregates
need retained Arc owners, and some owning temporaries and nested-scope values need
explicit cleanup. The compiler is not altered to accept the translations.

The updater follows upstream on each run. A later compiler revision can produce
different results; reproduction records the revision actually used.
