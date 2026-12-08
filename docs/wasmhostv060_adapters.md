# Extension WIT 0.6/0.7 compatibility adapter

`wasmhostv060` translates rank 536, including all 62 production functions and three original comments. The accepted version interval is 0.6.0 through 0.7.0. Its `Latest*` records represent the current WIT boundary, not application-native records; conversions preserve the original optional fields, order, unknown LSP kind numbers, and owned payloads.

TCP hosts in the older schema remain 32-bit IPv4 addresses in network byte order. Converting a concrete IPv6 address back is an error; converting an optional template logs the original warning and removes only the unrepresentable host. `DebugAdapterBinary` propagates concrete conversion failure. `MappedTask` translates this failure to the guest-visible result while retaining an outer native trap as a trap.

`Host` is the typed integration contract for missing Wasmtime and latest host imports. Host operations receive an owning clone of `WasmState.native`. They must retain that clone in their returned native task. A `Task` owns the native future lease; its required release callback cancels pending work and releases completed work. The host polls tasks with `pending`, `ready`, `failed`, or `trap` outcomes. No import returns fabricated success.

An application holds one `LinkerCache` for this API version and calls `linker` through its exclusive mutable borrow. It is the explicit V owner corresponding to the source's once-initialized static linker; callers receive shared leases of the same initialized linker. Borrowed project, worktree, and key-value resource drops intentionally do nothing, as in the Rust source. Owning native handles release through the last Arc owner and expose lifetime-bound borrowed leases.

The module's behavior tests cover nested ownership conversions, unknown completion tags, IPv4 round trips, IPv6 rejection/template fallback, and task error classification. The batch gate records the actual compiler revision, sanitized execution, imported positive control, and rejected use after move.
