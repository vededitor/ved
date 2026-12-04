# Sandbox translation and ownership

This module translates all 52 production function bodies and 355 production
comments in `crates/sandbox/src/sandbox.rs`, rank 107 at Zed revision
`1ee5d079e0c70319134f3579db345be210b808bb`. Both production sections are included:
lines 1–1487 and 2217–2347. The two inline upstream test modules are excluded;
the V tests exercise independent policy, adapter, and ownership contracts.

## Executable source logic

The port contains policy merging, minimal location covers, overlap validation,
read-exception intersection, platform capability rejection, lazy proxy creation,
Linux bind/descriptor pairing and one-shot validation-sender replacement, all
three platform wrap paths, proxy environment handling and event forwarding,
error conversion, and write-grant preparation/finalization/rollback/discard.

`Platform` makes the source's platform-specific branches explicit and testable
on one host. A real application adapter must select its actual platform. This
does not make one operating system's enforcement backend available on another.

## Ownership mapping

| Rust value or operation | V representation |
| --- | --- |
| Owned strings, vectors, maps, policies and command records | Owning V values, consumed by value and checked with `-ownership` |
| `&self`, slices and mutable state | Borrowed `&T` / `&[]T` arguments and `mut` receivers |
| Borrowed path accessors | Explicit apostrophe lifetimes tying the returned `&string` to its owner |
| Owned path/name wrappers | Explicit `Drop` markers enforce borrowed path lifetimes; their destructors explicitly clear owned fields |
| Cloned captured host location | `arc.Arc[CapturedLocation]`; clones retain the same pinned native inode |
| Owned fd, proxy, validator and temporary Seatbelt file | `NativeResource implements Drop`, with the native release callback supplied by the adapter |
| `Option::take` on unique live handles | A zero-or-one-element owning array and `pop()`, which transfers the sole owner |
| Normal sandbox destruction | Move the proxy handle into a background task; its destructor joins there |
| `drop_on_current_thread(self)` | Consume the sandbox and destroy its proxy synchronously before returning |
| Background proxy logger and forwarding sender | Move the stream into its task and retain a real Arc owner for the sender; release it after the first forwarding failure |
| `Result<Option<T>>` from dependency APIs | A result containing a typed owning record with an optional payload, since V does not accept a combined `!?T` return type |

Custom V destructors release their child fields explicitly through ownership-aware
replacement. Consuming teardown invokes the custom destructor explicitly so final native resources
are destroyed before return. Constructor snapshots clone the vector of Arc
location owners before consuming the input policy, retaining the same pinned
inodes without conditional field-move aliasing.

The private environment lookup returns an independent owned string snapshot at
the parser boundary rather than exposing a reference into a map that is about
to be rewritten. The lookup order, whitespace test, and original returned bytes
are preserved. Command data is independently owned, as in Rust; callers must
keep the producing sandbox alive while that command is running.

## Native adapter contracts

`NativeHost` is the typed boundary for modules outside this source file. Its
default enforcement, process, proxy, filesystem, and identity functions report
an unavailable adapter. They never execute an unsandboxed substitute, invent a
successful probe, grant an unverified bind, or return a fabricated filesystem
identity. The logging and event payloads are typed external boundaries as well.

The application must connect these operations:

- **Captured filesystem locations:** the `util` capture/reopen operation supplies
  raw and verified canonical paths, stable Linux device/inode identity, and an
  owned `O_PATH` fd. It also supplies `dup`, `openat("..", O_PATH | O_DIRECTORY |
  O_CLOEXEC)`, `fstat`, and close callbacks. The port walks those captured
  descriptors when checking Linux ancestry. It does not recanonicalize raw names
  during enforcement. `captured_location` is an adapter constructor for already
  validated captures, not a validator for arbitrary strings.
- **HTTP proxy:** parsing host patterns and upstream proxy settings, starting the
  proxy (a temporary Unix socket on Linux), event stream/sender operations, and
  listener teardown. The proxy handle's release operation must wake and join its
  listener. Every native handle must include its matching destructor.
- **Linux:** environmental bwrap probing, current-executable resolution, the
  one-client fd-validation sender, invocation construction, and re-exec launcher.
  A validation sender owns the duplicate descriptor vector passed to it until
  teardown. Its native implementation must not close those fds separately from
  their `NativeResource` owners.
- **macOS:** Seatbelt invocation generation and its temporary policy file. The
  adapter must use supplied canonical paths verbatim; re-resolving them would
  reopen the validation/enforcement race.
- **Windows:** Process Security Environment capability detection, spec creation,
  invocation wrapping, and launcher setup. Case-insensitive proxy environment
  replacement remains executable V code.
- **Process and filesystem:** blocking output collection; exact native `Path::components`/`PathBuf::push` projections (including
  Windows verbatim/UNC prefixes); single-component mkdir with a distinct `already_exists` result; `rmdir` that never follows a swapped
  symlink; recursive creation for macOS finalization; canonical path resolution
  through the pinned Linux inode or Windows junction resolution; and macOS
  canonicalization allowing a missing final component.

`GrantableWriteDir` eagerly creates only missing components on Linux/Windows,
tracks exactly what was created, and rolls back partial creation on a mkdir
failure. Discard removes that list in reverse order using `rmdir`. On macOS it
defers creation until `finalize`. Merely dropping this record does not remove an
approved grant. As in the source, a failure during canonical resolution after
successful creation is propagated without an additional rollback operation.

## Validation

Build the current unmodified V compiler using `bash scripts/update_v.sh` and
export its absolute path as `V_COMPILER`. Run:

```sh
bash scripts/validate_sandbox.sh
bash scripts/sanitize_sandbox.sh
python3 scripts/check_sandbox_ownership.py
python3 scripts/audit_ranks_107_109.py /path/to/pinned/zed --module sandbox
```

The validation command checks ownership, compiles an actual native shared library,
and builds/runs the focused V regressions. The sanitizer repeats those regressions under AddressSanitizer
with leak detection disabled for V standard-library GC values and test globals; explicit
resource-count assertions verify native destructors. The ownership script separately
checks accepted programs and rejected moves/escaping borrows. The source audit
verifies the exact pinned Rust blob, byte/line counts, body map and full comment
ledger. Actual compiler revision and executed results are recorded in
`docs/sandbox_validation.json` after validation.

Native OS enforcement and the live proxy require their external adapters; the
focused suite verifies the translated orchestration against typed deterministic
adapters and does not claim integration with those unported backends.

## Attribution

Modified V derivative of Zed, copyright its contributors, under GPL-3.0-or-later
as specified by `crates/sandbox/Cargo.toml`. See the repository `LICENSE`.
