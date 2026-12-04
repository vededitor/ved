# Dev-container client: adapters and ownership

This module translates `crates/dev_container/src/lib.rs`, rank 205 in `top400.txt`, from Zed revision `1ee5d079e0c70319134f3579db345be210b808bb` (Git blob `5d023a238f9055020467bc10b61057350bb34e14`). Production lines 1–1693 contain 62 function definitions/declarations and 11 real comment tokens. The trailing inline test module, lines 1694–1803, is excluded from the production inventory. `devcontainerclient/source_comments.v` retains every production comment verbatim with its original line number. The translation JSON maps every production function to executable V symbols, including the three required `StatefulModal` trait declarations.

## Local behavior

The module implements the safe environment-variable identifier conversion, settings defaults, context construction and environment overlay, action registration closures, template/feature picker delegates, all eight modal states and twelve messages, render trees and their action/click callbacks, both OCI fetch sequences, and the detached template application task. Dependency adapters expose individual imported operations. Matching, selection, deduplication, state transitions, render composition, async continuation decisions, error wrapping, and dismissal remain in V.

`TemplateOptions.possible_values` preserves an explicitly present empty enum, then proposals, then the default for string options; other types use the boolean order selected by the exact default string. Feature major versions preserve Rust's first-byte slice behavior: `10.0` produces `1`, and a multibyte initial character produces an empty string. Entry equality ignores transient picker selections just as the Rust implementations do. Feature selection compares the complete feature value; identical candidates cannot insert duplicate selected features.

The option sequence uses the iteration order supplied by the decoded Rust-style option map. Its equality remains independent of entry order. Backtracking subtracts two before replaying the normal advancement transition. Successful registry results are accepted only in the corresponding query state, while template errors still replace the current state. A failed feature query is logged and leaves the feature query state intact. Secondary feature confirmation remains available when the filtered list is empty.

`EnvironmentTask` upgrades the project environment weak owner, requests the local-directory environment with the system shell, filters non-UTF-8 process environment names and values, and overlays project values on the process environment. Missing or no-longer-updatable project environments fall back to the process environment. A missing adapter is a distinct explicit dependency error.

`RegistryTask` executes token, manifest, and first-layer blob requests in order, and annotates every returned item with its source repository. The feature token request intentionally uses `devcontainers/templates`, matching the source; the feature manifest/blob use `devcontainers/features`. The source's direct first-layer indexing remains a precondition, rather than being silently converted to an empty response.

`Job` represents the detached Rust futures. Registry jobs continue if the modal disappears and discard their weak update on completion. Apply jobs retain the workspace, choose the first visible worktree with a directory root, build the context, and collect the environment even when overwrite checking is disabled. An existing configuration requests confirmation; confirmation skips the second existence check. Apply failure is wrapped as `template_apply_failed`. A generated `.devcontainer/devcontainer.json` is opened with no selection and activation enabled. Open errors are logged before dismissal; a lost workspace update returns without dismissal. Jobs that do not generate the configuration dismiss without opening it.

The hard-coded `.devcontainer/devcontainer.json` is represented as an already validated Unix relative path. The two imported `RelPath::from_unix_str` conversions in Rust cannot fail for that constant; the unreachable second parser-error branch therefore has no separate native callback. Native `project_files` values must be canonical Unix relative paths. This preserves the reachable membership/opening behavior without inventing a different path parser.

## Imported-operation contracts

`Backend` owns one `NativeResource` and provides typed native request and scheduling/action hooks. Its default hooks return explicit missing-dependency errors. They do not return plausible success values. The production module performs no live HTTP, container execution, GUI event loop, or filesystem mutation without an installed backend.

| Contract | Native or sibling responsibility | Local responsibility |
|---|---|---|
| Workspace/context requests | Active directory, settings, HTTP client, filesystem, project environment, worktree enumeration and lookup | Context defaults, weak environment ownership, first directory-root selection |
| Environment requests | Read imported local-directory future and raw process environment bytes | UTF-8 filtering and project-over-process overlay |
| OCI requests | Imported token/manifest/blob operations and typed decoding into templates/features | Repository selection, sequencing, first layer selection, source annotations, error branches |
| Picker/focus requests | Allocate GUI entity/focus handles, bind weak picker callbacks, focus and key-binding lookup | Candidate matching, selection, toggles, confirmations, row/footer rendering |
| UI tree | Render the typed `Element` tree and route its typed `Trigger` callbacks | Every label, icon, style choice, navigation order, captured entry and event action |
| Template application | Existing sibling `read_default_devcontainer_configuration` and `apply_devcontainer_template`, supplied with owned context/entry arguments | Overwrite policy, future sequencing, source error variant, generated-path opening, dismissal |
| Error formatting | Existing sibling `DevContainerError::Display` | Preserve the error kind and payload, choose the source error title and render branch |
| Action hooks | `App::on_action`, active/new workspace lookup, modal toggle, detached scheduling | Owned callback captures and the exact local action/factory bodies |

`NativeRequest` and `NativeReply` own their payloads. The request hook borrows its request only for the call. An asynchronous native operation returns one `pending` object and must retain/copy any native arguments required after the call. `poll_operation` returns either a retained pending ticket or a completed reply. `NativeOperation` drops intermediate pending clones, releases the original ticket on completion, and invokes `cancel_operation` exactly once if dropped while pending. The scheduler owns `Job`, polls it until completion, and drops it on completion or cancellation. A scheduler must not duplicate a move-only job.

Native operation failures are represented by `NativeReply.errors`; an adapter-call error represents an unavailable context or missing dependency. The explicit dependency error code is 9001. `open_path` carries the selected tree ID, canonical relative path, no-selection contract, and `flag: true` for activation. Picker creation uses `flag: true` for the imported embedded-picker option.

The decoded scalar passed to `deserialize_string_or_bool` distinguishes strings, booleans, and other JSON kinds; this module performs the local string/boolean conversion and rejects other kinds. The OCI decoder is an imported dependency, rather than a source-local algorithm replaced by a callback.

## Rust ownership in V

`Object`, `Host`, `Modal`, and `Picker` use real `sync.arc.Arc`; their weak counterparts use real `sync.arc.Weak`. Every Arc/Weak generic argument is qualified with `devcontainerclient` to keep cross-module specializations unambiguous. Their destructors call the upstream Arc/Weak release methods. `Object.text`, `Object.native`, `Host.backend`, `Element.find`, and private guards expose explicit apostrophe lifetimes.

`NativeResource` is move-only and releases its imported native handle exactly once. `DevContainerContext`, native request/reply values, operations, jobs, states/messages, callbacks, action captures, and recursive elements have concrete cleanup boundaries. Optional owning payloads use zero-or-one owned arrays. Extractors pop the actual slot before moving its value, so cleanup sees the remaining live owners. Context and action/factory destructors destroy their actual fields; exact-count fixtures caught retained context owners and premature factory capture release during implementation.

Modal and picker cells contain ordinary owned payloads plus a mutex. The mutex is initialized after the Arc allocation reaches its final address. Private lifetime guards lock the payload and explicitly unlock before native callbacks, recursive transitions, focus changes, or callback execution. There are no owning `shared` fields. Rendering can retain a picker after the modal is destroyed; the picker keeps its delegate/native entity, while weak modal callbacks cease to upgrade. Native picker callback binding retains only a `WeakPicker`, preventing a reference cycle.

Owned candidate/entry arrays are traversed by index or drained by pop, avoiding implicit owning loop copies. Job and operation drops are idempotent under both explicit cleanup and ownership-mode epilogues. Futures retain the resources they need and cancel pending native tickets before releasing their captures.

The modal factory passes balanced retained captures to `new_modal` and then drops its own concrete owner. This avoids partial-field destruction of a consumed factory while preserving the source's single logical ownership transfer and final resource lifetime.

## Unicode provenance

`unicode.v` includes the verified pure tables and algorithms already used by this repository's `devcontainer/unicode.v`, with only the module namespace and borrowed safe-ID inputs adapted. The source is Rust 1.100 Unicode 18 data; existing provenance is recorded in `docs/devcontainer_unicode.json` and its MIT notice in `docs/licenses/rust_unicode_MIT.txt`. The copied helper preserves the Unicode alphanumeric property, full case expansion, and context-sensitive final Greek sigma. It does not substitute V's narrower per-rune casing. The table is local to this module so importing this port does not force compilation of the separate dev-container manifest port.

## Validation

The final source, exact commands, compiler revision, outcome, and validated file hashes are recorded in `docs/devcontainerclient_translation.json`. Validation uses the unmodified upstream ownership compiler, `-ownership -nocache -W -gc none -enable-globals -cc gcc -no-parallel`, and a private `TMPDIR`. The production gate adds `-no-skip-unused -shared` so every production body is checked and compiled. Behavioral fixtures inject typed native dependencies and make no live service requests.

The 19-group focused suite covers Unicode/settings/scalars, option precedence and entry equality, environment overlay/fallback, OCI ordering/errors, native cancellation, action capture lifetime, stale results, matching/selection, option backtracking and callbacks, render states, feature set semantics and footers, overwrite/apply/open failures, detached task lifetime, missing adapters, and picker retention after modal/workspace loss. Every fixture-created native resource must be destroyed exactly once; pending tickets must be cancelled at most once. AddressSanitizer and UndefinedBehaviorSanitizer run the same suite. LeakSanitizer is disabled for the V runtime allocation model; native owners are checked explicitly.

A read-only peer review against the complete pinned production source found no concrete local control-flow omission. That review included the valid constant-path representation described above.

For a dependency-free smoke expression, bind a string and call `safe_id_upper(&text)`. `NativeResource{}` is a public move-only type for compile-negative ownership checks; bind `owner := path_object('project'.to_owned())` and borrow with `owner.text()` to expose a lifetime tied to that owner.
