# Docker and Podman transport

This module translates rank 257, `crates/remote/src/transport/docker.rs`, from Zed
`1ee5d079e0c70319134f3579db345be210b808bb`. It covers all 37 production functions
and all 15 source comment tokens in lines 1–1093. The inline Rust tests are
replaced by focused V tests. `dockertransport_translation.json` records exact
function signature lines and V targets.

## Behavior

The connection discovers the platform, OS version, shell, and remote home in the
source's order. Delimited commands discard shell startup noise. Shell discovery
tries `$SHELL`, passwd, then `sh`. Binary setup retains channel/version naming,
the optional native development build, existing-binary detection, remote download,
local-download/upload fallback, and extraction. As in the source, extraction
command errors are logged and do not become extraction errors; quote errors do.
Remote download tries wget only when curl is unavailable, and preserves an
installed tool's actual download error.

Command builders retain argument boundaries, forwarded environment order and
validation, caller overrides, shell login arguments, interactive flags, tilde
expansion, and unsupported port-forwarding errors. The stdio payload merges and
filters environment before encoding; environment is not repeated on the Docker
command. TCP proxy commands execute the remote server inside the container.
Redaction conceals the complete value after each `-e`; the imported redactor
still handles embedded assignments and Rust debug escaping.

Directory traversal gathers file uploads and uses at most four concurrent native
workers. A completed upload frees a concurrency slot. Empty files have null stdin
and omit `-i`, preserving the OrbStack workaround. Nonempty upload owns the file,
copy, stdin, child, and output future. The copy/output race, post-copy timeout,
process-status priority, copy failure, and upload error context remain local V
logic. Dropping failed/cancelled tasks must cancel their native work. Proxy work
owns all channels and the child and rejects nonzero remote exit status.

## Required native boundaries

`Host` is the explicit placeholder interface for imported modules. It has no
successful default implementations. The native implementation supplies process
creation/output, filesystem metadata/iteration/opening, copying, future selection,
executor scheduling, delegate status and download services, global versions,
platform parsing, native path conversion, environment validation, redaction,
command encoding, and logging. `build_from_source` returns an absent value when
the source's debug/build-feature cfg is disabled. Result/Option combinations use
`OptionalPath` and `OptionalText` wrappers without collapsing errors into absence.

All `run`, `await_*`, `run_output`, filesystem and delegate calls execute on the
native task context and suspend that worker until their imported operation is
ready. `spawn_upload`, `spawn_directory`, and `spawn_proxy` take ownership of the
concrete V worker and call its `run` method. They must not move work back onto the
UI thread or substitute success for an unimplemented operation. `await_any_upload`
returns the completed slot or its error. A native process owns the full process
object, not just a numeric identifier; dropping the last owner enforces
`kill_on_drop`. `start_output` owns the child; `start_copy` owns the file and must
acquire/take the child's piped stdin, returning the native missing-stdin error if
unavailable. `select_copy_output` registers both wakeups and preserves which
operation completed first. Returned stdout/stderr strings are the source's
lossy UTF-8 projections. `NativePath` preserves OS bytes/code units and delegates
lossy display separately.

These synchronous-looking V methods are worker entry points around native await
contracts. This module alone does not provide a GUI scheduler or perform Docker,
Podman, network, or filesystem operations. Integration must implement `Host`.

## Ownership

Owned options, commands, paths, work items and channel groups move by value.
Connection read operations borrow `&DockerExecConnection`; builders make explicit
independent copies where the Rust source clones. Native resources are held by
real `sync.arc.Arc[Resource]`, with native destructor ownership and Weak expiry.
No pointer/ID is used in place of the owner. The positive imported fixture checks
shared counts, final native destruction, Weak expiry and repeated connection
borrows; two negative fixtures reject reuse of consumed connections and commands.

Initial focused validation used unmodified V 0.5.3 `c3eb07b214707c70793bfcede8198059c8bb599b`
with `-ownership -gc none -no-skip-unused`. Exact results are recorded by the
batch7 validator under `build/top400_batch7/dockertransport/validation.json`.

Final focused gate passed: all 37 production functions, 15 comments, 12 behavior
groups, two expected ownership rejections and the imported positive control.
The same 12 behavior groups also passed GCC AddressSanitizer with
`detect_leaks=0:abort_on_error=1`. Upload race regressions verify the copy-error
priority on timeout, process-exit priority, waiting for copy completion, and
cleanup of all four native owners. The remote binary path retains an actual
`Arc[RelPath]`; a clone-count regression verifies shared identity. Upload and
directory worker `run` methods consume the worker, preserving one-shot futures.

The final batch receipt records the subsequent complete focused-gate rerun on
unmodified V `7fc5ca674a0125a474fe0ad675900eb31a481c76`. The earlier sanitizer
result retains its original compiler revision in the batch report.
