# Rank 16: dev-container manifest validation

Date: **2026-11-29**. **No tests were written, ported, or run for this work.**

## Source and coverage

| Item | Recorded result |
| --- | --- |
| Source repository | `https://github.com/zed-industries/zed` |
| Pinned revision | `1ee5d079e0c70319134f3579db345be210b808bb` |
| Clone depth | 1 |
| Ranking | 16 in the existing `top50.txt` |
| Rust file | `crates/dev_container/src/devcontainer_manifest.rs` |
| Complete source | 420,622 bytes; 9,865 lines |
| Source SHA-256 | `b6b0d5b56a6ae807e3dc09e5b38b1d57b3f7ae95fb320648fed513c128596a5a` |
| Production prefix | Lines 1–3,438; 131,648 bytes |
| Production entries | 80; 78 distinct functions |
| Platform-specific pairs | `should_update_remote_user_uid`, `update_remote_user_uid` |
| Excluded inline test module | Lines 3,439–9,865, named `mod test` |
| Production comments | All 158 retained in the indexed V ledger |
| V module | `devcontainer` |

The provenance script checks the pinned source hash, uses a balanced module
scanner to exclude the singular inline test module, and maps every production
entry to real V declarations. Both Windows/non-Windows source pairs map to
platform-aware V implementations. No declaration-only or test-only production
helpers occur in this file's prefix.

These static checks completed with exit status **0**:

```sh
python3 scripts/record_devcontainer_translation.py \
  /path/to/zed/crates/dev_container/src/devcontainer_manifest.rs
python3 scripts/check_translation.py
```

The repository-wide checker passes for all fourteen translated source files.
Every mapped V symbol exists, and all indexed production comments match their
source text. Declaration/comment coverage does not establish runtime equivalence.

## Ownership compiler and native module

The compiler is V **0.5.2**, pinned at
`7fc0a72b4dedc8855ccb539f41831ba0ecb49a76`, with the existing
`scripts/toolchain/v-prealloc-map-rehash.patch`.

- Compiler binary SHA-256: `26551fe81c5ca47b971a8530c63f34ff5b3e1aabfde1aa30ec41f7c33cdd396b`.
- Compiler patch SHA-256: `fe331569a25bb7a316fe4feea0ed5b33d8f2a2eaa6f4f5e223dcc498f79c2ba5`.
- No additional compiler changes were required.

The existing allocator patch addresses the compiler runtime's map growth; it
does not remove target ownership checks. `-nocache -no-parallel` avoid previously
recorded compiler cache and helper-generation limitations.

The final whole-module native shared library compiled with exit status **0** and
an empty diagnostic log:

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -shared -o build/libdevcontainer.so devcontainer
```

This includes all module functions, including the external adapter entry points
and production paths unused by the example. Ownership errors were resolved with
borrowing and explicit clones. No `unsafe` blocks were introduced to bypass
ownership. The ordinary V formatter formatted the files; native builds use the
ownership compiler.

## Combined executable

The final combined native executable, including all thirteen modules, compiled
and ran with exit status **0**. The input hashes matched the current V files
before and after compilation. The build emitted existing unused-code notices,
with no errors or warnings. The new example output was:

```text
Dev container: /workspaces/zed.v; editor: v; metadata fields: 1; ID: 9f9c2445e4ae6c1b
```

The remaining repository examples also completed successfully. The
[build record](devcontainer_build.json) records compiler flags, final source
hashes and exit statuses. No test runner or test binary was invoked.

```sh
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel \
  -message-limit 1000 -o build/zed_acp_thread .
./build/zed_acp_thread
```

The example constructs a configuration snapshot, merges container/remote
environment values, substitutes workspace variables, filters metadata, and
computes the dev-container identity. It does not launch containers or invoke
external service adapters. Existing repository examples are retained.

## Source-review corrections

Review covered the three main sections—features, Compose, and image/lifecycle
operations—and independently checked shared helpers. Concrete corrections and
preserved details include:

- Each manifest rebinds its retained filesystem, HTTP, Docker and command-runner
  identities before host operations. Sequentially reusing a host does not route
  an older manifest through another manifest's resources.
- Missing, empty and false configuration values remain distinct, including the
  source's Compose build-object presence branch.
- Feature override ordering preserves duplicate IDs and disabled feature index
  behavior. OCI downloads select the first manifest layer exactly as the source
  does. The recursive filesystem adapter includes the traversal root and retains
  the dependency's item-error policy.
- Metadata expansion precedes resource merging. Mount target replacement,
  environment precedence, capability deduplication and user/image selection
  follow their source branches.
- Compose project naming retains all precedence and error policies, including
  explicit name fragments, environment and `.env` lookup, and path fallbacks.
- Dockerfile processing retains Rust LF/CRLF line behavior, Unicode whitespace,
  ASCII keyword matching, inline/override argument order and stage resolution.
- UID handling preserves Windows no-op behavior, Unix update decisions, native
  UID/GID parsing, and the complete generated Dockerfile. The literal source
  audit records its exact 1,637-byte shell body in the lifecycle map.
- Source-text review confirmed the complete post-start header, per-command
  status checks and marker-writing footer. The marker updates only after all
  commands succeed. Install wrappers and feature Dockerfiles retain their
  original generated shell behavior and quoting boundaries.
- Identity hashing retains zero-key SipHash-1-3, string delimiters, sorted labels,
  and UTF-8-safe feature-tag prefix slicing.
- Unicode identifiers and full casing use Rust 1.100.0's Unicode 18.0.0 tables,
  including `Other_Alphabetic`, expanded case mappings and final Greek sigma.
  The generator verifies the exact source hash and decoded table counts;
  [the Unicode record](devcontainer_unicode.json) includes reproduction details.
- Path parsing uses native compilation-target semantics. Parent/basename,
  trailing-dot and separator handling, drive/UNC/verbatim roots, relative
  prefixes, normalization and invalid UTF-8 basenames were reviewed. Unix
  builds keep Windows-shaped names as ordinary filenames.

## Integration boundaries

The operational Rust async functions become blocking V functions. Local
orchestration, decisions and errors execute in V; typed host adapters must wait
for real native filesystem, Docker/Podman, OCI, command-runner, schema decoder,
YAML and Regex results. An unconnected adapter fails explicitly. This module
does not implement an async executor or provide complete native backends.

Successful compilation, source-text audits and example execution do not establish
full equivalence for all container, OS, Unicode, failure or concurrency scenarios.
The user requested skipping tests. See the [adapter guide](devcontainer_adapters.md)
for the remaining integration contracts.

## Ranking and repository scope

`top50.txt` is unchanged. It retains the existing 100 ranked entries, original
filename and pinned source revision, with SHA-256
`ee7ed9b68d196440d0c145301b0738acd1043d65781b1075c7260b0a7b6d9a5f`.

This change adds rank 16 to the existing ranks **1–12 and 14**, giving fourteen
translated source files in thirteen modules. Ranks 13 and 15 remain outside this
checkout's translation scope. Existing tests and earlier validation records are
preserved; none of those test suites ran during this work.
