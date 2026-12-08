# Batch 14 compiler provenance

Batch 14 uses a freshly built production ownership driver from **unmodified
upstream V**, with `-ownership` enabled and the repository's `require_vprod`
requirement preserved. These identifiers record this run; they are not pins for
future translations.

| Item | Recorded identity |
| --- | --- |
| Upstream source revision | `2ca397c45647f94f834dc5397c6f2c1c253552e0` |
| Source version | `0.5.3` |
| Verified compiler version | `V 0.5.3 2ca397c (direct ownership driver)` |
| Compiler path | `build/toolchain/v/v_ownership` |
| Compiler SHA-256 | `448f4c3f133f2cd960dc7a36313f2be3321dea825033ae92e333548aa73adb6c` |
| Compiler size | `21792752` bytes |
| Embedded `@VCURRENTHASH` | `2ca397c` |
| Embedded bootstrap `@VHASH` | `ccf8a58f0bcd6d889391ca1b275d7c1aad5999b1` |
| Fresh upstream bootstrap `v1` SHA-256 | `9b64790505f23dfaac1605179bcb1f5e8bb26294a6c7cbcff95746887d2ff2df` |
| Fresh standalone formatter SHA-256 | `89943cddaee42d90ea77f411ae569d1056bf981a700423cf9f456430e3351174` |

## Required refresh and bootstrap

From the repository root:

```sh
VJOBS=1 bash scripts/update_v.sh
```

The script fetched current upstream `HEAD`, advanced the clean managed checkout
from `de05a774137c75386d2bac3ea7ada2a53b23bea6` to the revision above, updated its
upstream bootstrap dependency, and successfully rebuilt `v1`. Its upstream make
recipe used:

```sh
# Inside build/toolchain/v, as invoked by upstream GNUmakefile.
sh ./cmd/tools/vc_compat.sh ./vc/v.c cc -DCUSTOM_DEFINE_v1_fallback \
  -std=c99 -w -o v1 -- -lm -lpthread
```

The refresh was deliberately interrupted with exit code 130 when it entered its
ordinary `cmd/v` stage. Batch 13 had already demonstrated that this launcher build
exceeded this host's memory. This run does **not** claim a successful ordinary
launcher build or a newly observed out-of-memory failure. No ordinary
`build/toolchain/v/v` launcher is present.

## Successful production ownership build

Upstream [ownership documentation](https://github.com/vlang/v/blob/2ca397c45647f94f834dc5397c6f2c1c253552e0/doc/ownership.md)
documents the direct `vlib/v/v.v` ownership-driver entry point. After the refresh,
this command built it successfully from the current source:

```sh
zed_repo_root="$PWD"
cd "$zed_repo_root/build/toolchain/v"
TMPDIR="$zed_repo_root/build/tmp" VJOBS=1 \
  ./v1 -no-parallel -o v_ownership -gc none -prod -O1 -d ownership \
  -parallel-cc -cc gcc -cflags -pipe vlib/v/v.v
```

`-prod -O1` requests a genuinely optimized production compiler. `-parallel-cc`
splits generated C into compilation units, while `VJOBS=1` limits C compilation
to one worker. `-pipe` reduces temporary assembly-file storage. No compiler
source, production marker, ownership checker, or repository requirement was
modified.

The formatter was rebuilt from the same source:

```sh
TMPDIR="$zed_repo_root/build/tmp" \
  ./v1 -no-parallel -gc none -cc tcc -o vfmt cmd/tools/vfmt.v
```

Invoke the standalone formatter with its literal subcommand:

```sh
build/toolchain/v/vfmt fmt -w path/to/file.v
```

## Identity and ownership probes

The actual new driver compiled and ran a probe inside this repository, preserving
the production compiler requirement. It printed the embedded source and
bootstrap revisions above, then successfully consumed an `Owned` record. A
separate negative control consumed the same record and read its string field
afterward; the compiler rejected that read with `use of moved value` and exit
code 1. The positive compilation and execution both exited 0.

The probes used:

```text
-ownership -nocache -cc gcc -cflags -pipe -gc none -no-parallel
```

Ambient compiler flags were cleared, `V_SKIP_VVMRC=1` was set, and the managed
source's tracked working tree and index were verified clean. The probe report
is ignored build output at `build/batch14_toolchain/toolchain_identity.json`.
These setup probes establish compiler identity, the production requirement,
and a functioning ownership rejection; per-module validation reports establish
the translation behavior and sanitizer checks separately.

Compiler builds and translation gates remain globally serialized on this host.
The ownership cleanup limitations documented in batch 13 still apply; this
refresh did not change the relevant ownership lowering. New translations must
use explicit owning boundaries and targeted lifetime tests where those known
cases arise, and must not claim exhaustive leak checking when sanitizer leak
detection is disabled.
