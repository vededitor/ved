# Windows Process Security Environment translation

`windowspsec` translates the 25 production functions and all 69 production
comment tokens in `crates/sandbox/src/windows_psec.rs`, lines 1–723, at Zed commit
`1ee5d079e0c70319134f3579db345be210b808bb`. Inline Rust tests are outside this
production inventory; V behavior tests exercise policy encoding, launch order,
failure cleanup and ownership. `windowspsec_translation.json` maps declarations
and local closure helpers to their source lines. Original comment text also
remains in source order in `windowspsec/source_comments.v`.

## Local logic and wire format

The V implementation constructs grants from fixed drives, writable/protected
paths, deny rules and read exceptions. Volume-root write grants expand to actual
top-level directories. Missing protected paths are omitted; inaccessible paths
remain protected. Most-specific grant/deny ordering and duplicate/order retention
are preserved. Junctions, failed entries, failed type queries and failed
canonicalization follow their individual source branches.

The encoder writes an actual `PSEC` FlatBuffer using the field slots and widths
of the [Microsoft schema](https://github.com/microsoft/mxc/blob/main/external/windows-sdk/ProcessSecurityEnvironment.fbs).
It emits version 1.0, clipboard restrictions, optional filesystem string vectors,
and the exact none/proxy/all network policy and capability combinations. Empty
vectors are absent. Native path strings use lossy UTF-16 conversion, as Rust's
`to_string_lossy` does. The schema-specific writer patches forward offsets after
reserving a parent table; FlatBuffers permits varying object order, as described
in its [format specification](https://flatbuffers.dev/internals/).

The clipboard mask is `2 | 4`, matching Microsoft's
[JOB_OBJECT_BASIC_UI_RESTRICTIONS definition](https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-jobobject_basic_ui_restrictions).
Tests inspect the resulting binary with an independent decoder and also supply a
handcrafted foreign layout. The borrowed `SpecTable['a]` verifies table, vector,
offset, UTF-8, alignment, range and termination constraints before exposing
read-write paths. Like the source's `flatbuffers::root`, it verifies the selected
root type without adding a file-identifier check or validating unrelated policy
fields. Malformed-policy tests cover truncation, bad offsets and count overflow.

The launcher preserves the untouched command tail, Rust Unicode leading-space
trimming and strict URL_SAFE_NO_PAD base64, including nonzero trailing-bit
rejection. It installs the control handler, disables Windows error reporting,
pins grants through environment creation, passes explicit deduplicated standard
handles, computes attribute-storage ceiling division, applies console/job flags,
passes the current environment block, cleans native setup resources, waits, and
returns the child status. Environment-free errors retain precedence over the
saved process-creation error. Launcher invocation still depends on the exact
second OS argument, and command-line conversion rejects invalid UTF-16.

## Required imported services

`Host` is a required dispatch interface for untranslated Win32, `std::fs`, native
`Path`, `dunce`, CLI discovery and logging operations. None has a successful
default. The native binding supplies raw errors and owned handles; V retains all
source-local policy, parsing, launch and cleanup decisions.

`NativePath` stores arbitrary UTF-16 units, including unpaired surrogates.
`path_starts_with`, `path_equal`, `simplified` and `canonicalize` must implement
Windows Rust-path semantics. They must not substitute textual-prefix matching,
arbitrary case folding or UTF-8 round trips. `DirectoryEntry.valid` represents
the per-entry `read_dir` result. The separate `entry_file_type` import executes
only for successful entries and can fail independently.

`load_library` receives `processmodel.dll` and `LOAD_LIBRARY_SEARCH_SYSTEM32`.
`get_proc_address` receives each exact source export name. The create/close
exports are required; version/support queries are optional. `ProcessState` is
owned once per native process and implements the two synchronized Rust
`OnceLock`s, including caching failed export initialization and accepting only
the first launcher path. The DLL deliberately remains loaded for process life.

`open_folder` receives `FILE_LIST_DIRECTORY`, `FILE_SHARE_READ | FILE_SHARE_WRITE`
without DELETE sharing, `OPEN_EXISTING`, and `FILE_FLAG_BACKUP_SEMANTICS` through
the explicit `OpenFolderOptions` fields. Its adapter maps native access denial
to error code 5. `final_path_name` performs `GetFinalPathNameByHandleW` with
`FILE_NAME_NORMALIZED`, filling the supplied 32,768-unit buffer and returning the
native length. V enforces the length and same-path check while the handle is
owned. `std_handle` maps 0/1/2 to STD_INPUT/OUTPUT/ERROR_HANDLE, preserving native
null/invalid values and failures.

`attribute_list_size` models the sizing call's output even though that Win32
call reports insufficient buffer. `initialize_attributes` receives zeroed
storage in native words and returns a handle whose release callback invokes
`DeleteProcThreadAttributeList`. `attach_security_environment` supplies attribute
`35 | PROC_THREAD_ATTRIBUTE_INPUT` and the native HANDLE size;
`set_inherited_handles` supplies `PROC_THREAD_ATTRIBUTE_HANDLE_LIST` and the
native byte length. Bindings must maintain these native pointer borrows until
`CreateProcessW` returns. V keeps the storage, security environment and handle
array alive for that interval.

`create_process` receives the mutable NUL-terminated UTF-16 command, null
application/current-directory/security arguments, explicit inheritance flag,
extended startup information with `cb = sizeof(STARTUPINFOEXW)` and
`STARTF_USESTDHANDLES`, the exact standard handles and current environment block.
`ProcessFlags` represents EXTENDED_STARTUPINFO_PRESENT, CREATE_NO_WINDOW,
CREATE_BREAKAWAY_FROM_JOB and CREATE_UNICODE_ENVIRONMENT without depending on
the compiler host's headers. `wait_for_process` performs an infinite wait and
discards the wait result, matching the source. A real `exit_process` does not
return; the mock returns so tests can inspect the cast status and error 126.

## Ownership and remaining integration

`OwnedHandle`, `SecurityEnvironment`, `Handles`, `EnvironmentBlock`,
`ProcessInformation` and `CreationResult` have exclusive `Owned`/`Drop`
semantics. No handle clone is exposed. Native destructors are required and run
once; borrowed native views are lifetime-bound to their owner. `SpecTable['a]`
borrows the policy buffer. Guard helpers transfer native owners by removing
them from concrete collections, leaving each source guard empty after success.
Root-scope idempotent cleanup also covers early errors. Successfully created
process/thread handles stay owned if subsequent environment-block freeing fails;
this closes a native-resource leak in that Rust error path without changing its
reported error or successful launch order.

The test host allocates and frees actual native heap resources. Counters and
`Weak` expiry verify the native lifetime in success, redirect rejection,
partially pinned grants, every launcher failure phase and cleanup-error paths.
The test adapter's limited path behavior is fixture-only. Production paths and
the real Windows ABI still require a Windows host implementation and live PSEC
integration testing; passing the module gate is not a claim that this Linux
validation environment executed Windows sandboxing.
