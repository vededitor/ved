# Docker client translation

This module translates rank 265, `crates/dev_container/src/docker.rs`, from Zed
`1ee5d079e0c70319134f3579db345be210b808bb`, blob
`adce9a90d619f5cfa0002e757b6ef09cf0208a54`. Its 754 production lines contain
39 mapped function/trait declarations and 36 comment tokens. Inline Rust tests
are excluded by `top400.txt`; focused V behavior tests cover the translated code.

## Preserved behavior

The command builders preserve argument order, repeated filter/file flags, the
different inspect/ps format strings, the `pull --` separator, Docker versus
Podman detection, explicit BuildKit overrides, and classic-builder environment
variables. Container exec preserves the source's space-joined inner command and
ignores the inner command's environment, as the Rust implementation does.

Discovery probes `buildx version` only when neither Podman nor an explicit
setting decides the result. Inspect first attempts the local lookup, then pulls
on either missing output or a failed lookup, and retries inspect even when pull
fails. A missing retry result becomes `CommandFailed`; the retry's own errors
propagate. Process spawn/wait failures, non-success statuses, script failures,
and multiple matching containers retain their distinct source error categories
and logging behavior. The ps parser validates every record before deciding
whether the result is empty, singular, or ambiguous. Its empty-input test uses
Rust's Unicode whitespace set.

The serde callbacks preserve environment maps versus sequences, null handling,
key-only environment entries, first-equals splitting, duplicate-map replacement,
strict string labels, integer/string port fields, the full u32 boundary, nullable
vectors and labels, nullable top-level volume entries, and metadata that may be
one object or an array of objects. Compose short-volume parsing preserves both
source and target Windows drive prefixes and intentionally discards the short
syntax mode, matching the assigned Rust function. Typed record conversion and
serialization retain PascalCase names, the ps `ID` alias, required/default
fields, option omissions, and empty-vector omissions.

## Missing sibling/native boundaries

`Host` is the typed boundary for `util::command::Command::output`,
`command_json::evaluate_json_command`, and `evaluate_yaml_command`. It must
start an asynchronous native operation and return an owning `Ticket`; polling
must return promptly with `ready: false` while pending. Inspect and Compose
evaluation must apply the same native decoder/error behavior as their Rust
counterparts. `ProcessOutput` strings must use Rust's lossy UTF-8 conversion of
the original output bytes. `NativeRelease.release_ticket` releases the native
future and captures, including pending-wait cancellation according to that
native command implementation; it does not prescribe additional process-kill
behavior.

`JsonCodec` supplies the unavailable `serde_json_lenient` parser/stream parser
and scalar/object JSON formatter. It must retain all numeric precision, use the
upstream lenient JSON grammar and error rules, validate wire-level typed record
requirements (including duplicate known fields), and produce independently
owned `Value` trees. The stream boundary is used for DockerPs records; the
metadata boundary accepts JSON values/maps, whose duplicate-key behavior is
last-value-wins. The V callbacks implement selection, filtering, conversion,
error mapping, and cardinality checks locally. `serde_types.v` operates on
already parsed values; it cannot recover duplicate wire fields that an adapter
has already collapsed into a map. No JSON/YAML parser, Docker daemon, process
runner, or logging sink is silently replaced by a successful default.

`MountDefinition` is a typed sibling adapter matching the pinned
`devcontainer_json.rs` fields. Its `options` field remains skipped by serde,
and `read_only` is omitted when false. The existing broad `devcontainer` module
contains its own sibling facade types; this focused module does not alter its
native integration or claim that the editor is wired to these new operations.

## Ownership and async representation

`DockerClient` returns owning, resumable `DockerTask` values. Rust immutable
arguments use borrowed V parameters, including optional borrowed service lists;
consumed filter vectors and inner commands remain by-value owners. Command
construction copies the immutable argument data into the task before it is
scheduled. This gives the V future owned captures without retaining references
to a caller across suspension; all valid Rust callers observe the same captured
values. Each task retains its immutable capture with `sync.arc.Arc` and owns its
pending native ticket. Taking a result removes it from an owning carrier.

Task and ticket destructors release captures, drain pending/result owners, and
free their backing arrays. Destruction is idempotent, and indirect Arc
destructors are marked used for importing executables. Tests observe exact native
release counts and Weak expiry after completion, explicit destruction, and scope
exit. Successful Weak upgrades are not used as discarded temporary comparisons.
Structs containing strings, vectors, maps, options, and results are actual V
owners; derived `IClone` supplies independent copies where Rust clones.

The latest compiler rejected a generated C clone of a borrowed map inside an
array (`**entry` on a map). A source-level borrowed-map copying helper avoids
that compiler code-generation shape while preserving independent cloned values.
The compiler source was not modified. No unneeded borrowed view API is exposed
by this module, and no accepted compiler probe is counted as a negative control.

## Validation

```sh
V_COMPILER="$PWD/build/toolchain/v/v" \
  python3 scripts/validate_top400_batch4.py --module devcontainerdocker
```

The focused gate passes on unmodified V 0.5.2 `929a437`, full revision
`929a437f0278ec29a60348bfc04f629b09c28b30`, with `-ownership -enable-globals
-no-parallel -cc gcc -gc none -nocache`. It compiles all declarations with
`-no-skip-unused -shared`, runs 25 behavior groups, checks two genuine rejected
moves, and compiles/runs an importing Arc/Weak ownership control. The behavior
executable also passes AddressSanitizer and UndefinedBehaviorSanitizer with
`ASAN_OPTIONS=detect_leaks=0` and `UBSAN_OPTIONS=halt_on_error=1`. The tests use
deterministic typed native/codec fixtures and do not launch Docker or claim
native parser/daemon integration coverage.

`devcontainerdocker.Command{}` is a public value for the combined link smoke.
