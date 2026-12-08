# LSP extension commands (#490)

The five command implementations share a tagged `Command` while preserving
their distinct request methods, names, parameter shapes, optional responses,
anchor rules and protocol conversions. Commands are explicitly `Owned`, as the
Rust structs do not implement Copy. Consuming response handlers transfer their
payloads; inspection and request conversion borrow commands and buffers.

Existing `lspcommand` supplies Arc-owned buffer/store leases, URI encoding,
UTF-16 conversion, CRDT anchors, native location resolution, buffer sharing and
protocol locations. `Execution` retains those handles across asynchronous host
scheduling and is consumed exactly once by completion. Native LSP I/O remains
the host's typed service boundary, with existing adapters returning errors when
unavailable.

Cargo and shell runnable payloads are selected by the JSON `kind` discriminator.
Cargo override splitting, environment, workspace-root priority, argument order,
the `--` separator and shell-specific escaping are retained. `tasktemplate`
provides the complete existing task schema and JSON codec; `shellutil` supplies
native shell detection and quoting. Task execution itself is outside this file.
All flycheck notification methods and optional document parameters are exposed.

`Runnable.to_json` and `RunnableArgs.to_json` reproduce serde's flattened
`kind`/`args` shape using concrete variant codecs, without V `_type` metadata.
Location fields use LSP camelCase names; absent location/workspaceRoot and empty
environment maps are omitted, while absent overrideCargo serializes as null.
Deserialization requires label, cwd, shell program, kind and args. Missing Cargo
vectors/maps retain serde defaults; present null or mistyped collections are
rejected. Complete LSP location ranges and positions remain required.
