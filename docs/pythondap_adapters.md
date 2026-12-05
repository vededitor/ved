# Python debugger adapter

This is the complete production translation of rank304,
`crates/dap_adapters/src/python.rs`, at
`1ee5d079e0c70319134f3579db345be210b808bb`. All fifteen production functions and
eleven production comments are mapped. `schema.json` is the exact JSON value
from the Rust `json!` schema expression, embedded into the V module.

The port implements environment-file ordering and explicit-env precedence,
default console/cwd behavior, argument overrides, normal and connect attach
modes, duplicate host/port errors, source-compatible u16 port conversion,
Python interpreter probing, toolchain search order, wheel discovery/update,
base virtual-environment creation, cached-failure fallback, scenario conversion
and child labels. Arbitrary JSON configuration values retain numeric precision
through an explicit number type; cloned configurations are independent.

The two asynchronous Rust OnceCells become separate actual Arc allocations,
each containing an initialized native mutex and a cached owned success/error.
Only the first caller initializes a cell, and failures are cached too. Returned
paths retain their own Arc owner. The adapter may be called on the native
background executor; Host operations wait for their native completion, so the
translated control flow and initialization exclusion match the Rust awaits.
No UI thread should execute blocking Host methods. Holding the initialization
mutex across its initializer intentionally serializes concurrent callers.

`Host` is a required typed boundary for missing native filesystem, HTTP,
subprocess, path, DAP and toolchain services. It has no successful defaults.
The dotenv boundary returns individual valid/invalid parsed records; local code
skips malformed records and merges valid records in order. Native path methods
must implement the platform's Rust Path/RelPath semantics, including root
stripping and relative normalization. HTTP response bodies retain real Arc
native owners with exactly-once release contexts. `configure_tcp` and
`request_kind` stand for the imported DAP helpers, including their validation
and defaults. Process outputs preserve both streams and exit status; native
lossy UTF-8 conversion supplies error text.

The source's std::fs versus delegate-Fs distinction is represented by the
method contracts: directory creation/wheel discovery use the local native
filesystem; environment reads, cached metadata/removal and adapter-directory
listing use the delegate filesystem in its native implementation. Native
services must preserve that routing even if backed by the same filesystem.

Validation uses latest unmodified V
`03b6396996becea6f8a2d9fbce698aa978dcd54c` with the explicit ownership checker,
`-ownership -nocache -W -no-skip-unused -gc none -cc gcc -no-parallel`.
Eleven behavioral groups cover precedence, unsupported envFile preservation,
arguments, defaults, probes, cached success/error ownership, downloads and
fallback, attach conflicts/port conversion, toolchain selection and schema.
The negative fixtures exercise a real consuming scenario-conversion API and a
native Arc borrow escaping its local owner; the positive fixture verifies
retained owner lifetime. The batch4 validation report records final build,
fixture and sanitizer results. Live native integration remains an adapter task.
