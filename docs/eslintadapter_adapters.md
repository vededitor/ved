# ESLint language-server adapter translation

This module translates all production code in pinned `crates/languages/src/eslint.rs`, lines 1–641 (rank 350, 19 functions and 12 comment tokens). Inline Rust tests are excluded from coverage; behavioral regressions exercise all translated orchestration and configuration branches.

## Native boundaries

`NodeHost` supplies the native Node executable and npm commands. `InstallHost` supplies GitHub asset URLs and smol filesystem operations. `DirectoryStream.next()` preserves a failed iteration independently from end of stream. `LspDelegate` supplies worktree identity, file URI conversion, package-version lookup, download services, and glob compilation with `literal_separator(true)`. `GlobMatcher` supplies only the external glob predicate; the complete parent-walk and last/outermost match algorithm remains in this module.

`SettingsHost` supplies GPUI-context settings lookup and the existing sibling `merge_json_value_into` utility. The typed `Uri` record contains the native URI scheme and the result of converting it to a file path. A failed conversion is `none`. The worktree URI string is supplied by the delegate, including the source empty-string fallback on conversion failure. No network, filesystem, parser, npm, glob, or settings operation silently succeeds in an unconnected placeholder.

## Preserved production behavior

The adapter retains version 3.0.24, platform archive selection, destination layout, metadata-cache checks, old-download removal, first-entry rename, Windows shared-directory copies, npm install/compile ordering, process arguments, cached-node failure handling, and code action names. Config discovery walks nearest ancestors only within the worktree; flat config precedes legacy config within each directory. Version gates select all supported file extensions, including ESLint 10 TypeScript variants. Only ESLint 8.21–8.56 flat configuration and ESLint 9 legacy configuration override server defaults.

Workspace defaults, requested-file filtering, location-specific settings, user-override precedence, and the empty-key LSP response wrapper are translated. Working-directory parsing retains serde's untagged variant order and missing-versus-false flags. Selection retains last-mode override, a longer matching directory replacing a shorter one, first-wins ties, original URI behavior, and the shallowest matching glob ancestor. Lexical path joins retain parent components instead of canonicalizing them. The path-component implementation preserves native roots, disk and UNC prefixes, leading relative dots, and verbatim boundaries. Disk-prefix comparison normalizes only its drive letter; ordinary directory components remain case-sensitive. A Windows root-only setting such as `\packages` joins onto the workspace drive or UNC prefix, while a full drive/UNC path replaces it. The platform-specific core has focused Windows regressions executable on Unix hosts.

## Ownership and scheduling

`FetchServerTask` owns the moved version and destination plus cloned NodeRuntime/delegate owners. `WorkspaceConfigurationTask` owns the consumed adapter Arc, delegate clone, optional toolchain, URI, and settings service. Native scheduling can move these payloads to its executor; `run()` consumes each continuation. A cancelled pending task releases its captures without starting operations. Consuming free-function boundaries ensure normal, early-error and cancellation paths retain Rust ownership semantics without owning raw function closures. Native host completion calls are synchronous boundaries for external awaited operations; actual executor integration remains a host responsibility.

V's unsupported nested `Result<Option<T>>` is represented by a Result containing a record with an optional field. This preserves all three outcomes. JSON uses the upstream `json2.Any` type, with explicit deep copying for independent values.

## Verification

Run `V_COMPILER=build/toolchain/v/v python3 scripts/validate_top400_batch3.py --module eslintadapter` with latest unmodified upstream V. The module gate audits exact source functions and comments, compiles every production declaration with `-ownership`, runs behavioral regressions, and requires negative ownership diagnostics plus a positive control. Runtime regressions verify captured Arc counts, last-owner Weak expiry and directory-stream destruction on success and failure. Native external services remain represented by typed fixtures during tests.

## Native destruction and owning scalar records

Every native host interface includes a required `drop()` operation, preserving destruction behind Rust trait objects. Directory streams and compiled glob matchers use explicit owning carriers with idempotent deferred destruction. This handles normal scope exits, empty streams, stream errors, failed renames/npm operations, and failed copies without relying on incomplete upstream inference for a returned interface local. Shared native services retain their identity through real `sync.arc.Arc` handles.

The otherwise-unused `Option<Toolchain>` async argument is retained in the workspace continuation until cancellation or completion. Its native handle has exact count and final Weak-expiry controls. `EslintSettingsOverrides` is owning and cloneable, matching Rust Clone without Copy; `ModeItem` is owning despite its scalar discriminator. Producer-side explicit owned path returns retain move checking across imported modules.

A detached continuation retains a cloned delegate Arc and settings service supplied by its native scheduler. Ancestor iterators materialize owned path strings. These adapter choices provide independent lifetime-safe V values around missing native scheduling and path types; algorithm inspection still uses borrowed parameters.

The final focused gate passed all 19 production functions, 12 comment tokens, 17 behavior groups, 4 negative ownership fixtures and 1 positive control on unmodified V 0.5.2 at `5f62b5079ebf2dea05773c4f9a606dced7345d60`. The original 14 groups passed AddressSanitizer and UndefinedBehaviorSanitizer before the path correction with `ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1`. Exact native-resource drop counts, captured Arc counts and final Weak expiry are asserted independently of the standard library's allocator behavior.
