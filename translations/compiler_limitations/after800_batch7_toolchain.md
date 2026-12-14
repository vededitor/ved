# Batch 7 toolchain record

The translation gates use **V 0.5.3 d5b0a85**, source revision `d5b0a851e03d2dd6c9f8f8db8911af0431a692ae`,
from the unmodified upstream `https://github.com/vlang/v.git` checkout.
The repository updater followed upstream rather than applying any historical
compiler pin or patch.

- Compiler executable SHA-256: `9fdd2fc82bb448f3e88834154addb552c76eab8030b1386d62458b2b186a2494`.
- Ownership guide SHA-256: `db5bcd69739efa607f66adb97216a70691cc45383ee3c4a8ff9199f3d954e190`.
- Source ranking revision: `1ee5d079e0c70319134f3579db345be210b808bb`.
- Selection baseline: `1ccb7a8961fa0173b6fbd2c1bd31fa5afa3b1eed`.

## Build

```sh
CFLAGS=-pipe bash scripts/update_v.sh
export V_COMPILER="$PWD/build/toolchain/v/v"
export TMPDIR="$PWD/build/tmp"
```

The updater uses the upstream two-stage bootstrap with
`-prod -d ownership -prealloc -parallel-cc`. No compiler source was modified.
The actual source revision and executable fingerprint also appear in every
module receipt and the aggregate report.

## Validation configuration

```text
-ownership -nocache -cc gcc -cflags -pipe -gc none -no-parallel -no-skip-unused -W
```

Production module builds use `-shared`; the independent behavior binaries and
imported controls compile, link and execute. Negative controls must fail with an
ownership-specific diagnostic, rather than any arbitrary parser or link error.
Selected resource suites and the final combined program also use GCC
`-fsanitize=address,undefined -fno-omit-frame-pointer`, with fail-fast sanitizer
settings. Leak detection is disabled. Explicit Arc reference-count, weak-expiry,
native final-release and descriptor-close assertions check selected release paths;
the reports do not claim general leak freedom.

## Observed upstream limitations and adaptations

The current ownership compiler accepts some generic factory escapes involving
raw borrowed fields. The sandbox resolver instead consumes or explicitly
duplicates its root descriptor and retains owned process-service handles. Its
runtime tests prove that the returned resolver survives the caller's scope and
releases its actual descriptor and service owners.

Selected optional owning projections, implicit cleanup paths and
`drop_owned(receiver.field)` required representation changes or direct idempotent
resource destruction. The modules use explicit presence flags, owned snapshots,
Arc/Weak retention and direct drop operations where their tests exposed these
problems. Borrowed accessors use current apostrophe lifetime syntax and, where
needed, an owner with a destructor to make the compiler tie the borrow to its
source. Per-module adapter guides describe each material API adaptation.

Streaming-diff benchmark chunks retain an Arc owner and expose owned text
conversion. This prevents a public borrowed slice from escaping or surviving an
owner move that the current checker did not reject. Keybinding hints render
through a local borrowed adapter over the sibling's public primitives because
the sibling's consuming render method omitted receiver destruction in generated
C. Explicit cleanup and final-owner regressions cover both original and temporary
values without modifying that sibling or the compiler.

The upstream formatter tool failed to build under this ownership-enabled compiler
with moved-value errors in `cmd/tools/vfmt.v`. Formatting was maintained directly;
no formatter success, compiler patch or older-toolchain validation is claimed.
