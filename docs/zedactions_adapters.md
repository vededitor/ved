# Zed action declarations

Pinned source: `crates/zed_actions/src/lib.rs`, rank 465, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All four explicit functions, 204 production comment tokens, 37 struct
declarations, enum payloads, settings-path constants, and the outline callback
slot are translated. The macro expansion includes **150 concrete action types**:
114 actions emitted by `actions!`, 35 struct actions, and `Spawn`. The generated
metadata retains namespaces, custom names, deprecated aliases, documentation,
JSON exclusions, registration exclusions, required/default/optional/skipped
fields, and unknown-field rules. `generate_types.py` checks the source blob and
reproduces the typed declarations, codecs, schemas and action implementations.

The port integrates with the existing `gpuiactions.Action` and
`ActionRegistry`. `register_actions` installs the 146 unconditional public
actions; `BuildOptions` adds the two WSL actions when the caller's target is
Windows or its build has debug assertions. The two internal `no_register`
actions still implement the action interface but are not inserted. Their
`no_json` builders return the source's explicit unsupported-JSON error.
GPUI's source derive ignores JSON payloads for unit actions and exposes no
schema for them; the port preserves those cases, including unit structs that
also carry serde attributes. The empty `init_actions` retains the source's
linker-retention initialization hook; runtime registration uses explicit V
factories instead of Rust linker inventory.

Strings, paths, vectors and compound action values are owned and explicitly
cloneable. `Arc<str>` and GPUI `SharedString` use real `sync.arc.Arc[string]`
storage; cloning retains the allocation, reads borrow it, and custom destruction
releases it. Action equality checks concrete types and payload values. The three
data-bearing enums use a typed variant tag and typed payload fields; codecs and
constructors populate only the active payload, and equality ignores inactive
storage. `Spawn` tries its untagged alternatives in Rust order, including falling
through to `ViaModal` when otherwise unknown name/tag fields are malformed.
Derived named structs also retain positional-array decoding, including Serde's
distinction between an absent optional map field and a missing sequence element
without an explicit default. Internally tagged branch targets accept their
tag-first sequence forms; untagged task variants remain map-only.

The native outline callback is an explicit application-owned global slot with
shared, locked state and one-time initialization. View/window/application IDs
are typed native adapter arguments; the slot does not pretend to own a running
GPUI application. The host retains one slot for the source `TOGGLE_OUTLINE`
static and can clone it across its users. The slot releases its shared owner
when no handles remain.

Native action dispatch, actual settings/worktree/task operations, and GUI
resources belong to other modules. This source only declares action payloads
and metadata; its port does not execute those downstream operations.
