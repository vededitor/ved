# Agent tool picker boundaries

The rank 860 port implements all seventeen production functions. `Host` supplies
native Picker creation, focus handles, dismissal events and settings-file
scheduling. Picker creation consumes the delegate; the native entity must retain
it until that entity is destroyed. Built-in pickers use a uniform list, MCP
pickers use a variable-height list, and both are embedded. Native resource
tokens have release callbacks and shared ownership. Missing creation, focus and
settings-writer adapters return errors; applications must also connect dismissal
to the native event emitter.

## Shared constructor inputs

`builtin_delegate_shared` consumes the existing vector of shared tool-name
owners, preserving their original allocations and order. The current checker
rejects repeatedly popping owning Arc elements, so the implementation retains
each existing handle and releases the consumed vector at return. It allocates no
replacement name strings or Arc control blocks. `mcp_delegate_shared` borrows
`SharedRegistryServer` records and clones their existing shared server IDs into
the header and tool items. Registry tool-name keys are copied into new shared
names, matching the source constructor. The string-based constructors allocate
shared inputs and forward to these canonical implementations.

The caller supplies the ordered registry snapshot, profile ID and complete
profile settings. These records replace access to untranslated registry and
settings services. `ModelSelection` preserves its complete encoded value
without inspecting or rewriting it.

## Matching, callbacks and task lifetimes

Query matching is implemented in V as the source's case-sensitive substring
search; this file does not require an external fuzzy-scoring service. Matching
groups built-in tools first, sorts server IDs, preserves tool order within each
group, and emits a server heading only when that group contains matching tools.
Headings cannot be selected. Header spacing and borders, selected tool rows,
check icons and both placeholder strings are retained in typed render commands.

The native executor schedules the owned `MatchTask.compute` background phase and
the `ToolPickerDelegate.apply_matches` UI phase. A task owns its query and retains
the immutable item collection, while its Picker target stays weak. Applying a
result upgrades and checks that target, replaces the filtered items, and clamps
the current selection index. A missing target returns false for native
diagnostic handling. Dropping an uncomputed task or completed result releases
its captures. Tasks do not retain the delegate or filesystem. Dismissal upgrades
the delegate's separate weak outer ToolPicker target only for the callback.

## Settings and integration

Confirmation ignores headings and invalid indices, dismisses an empty picker,
and toggles local profile state before scheduling an owned `SettingsWrite`.
That request retains the filesystem and owns the profile defaults, tool name
and optional server ID needed by the deferred update. `SettingsWrite.apply`
inserts missing agent/profile containers, initializes only absent profiles,
preserves existing profile fields, and updates the selected tool flag. Native
code must retain the request until execution or cancellation and provide file
reading, serialization, persistence and asynchronous error reporting. A writer
error leaves the local toggle in place. MCP rendering uses the enable-all
fallback for missing entries; confirmation uses the source's false explicit
entry default before toggling.

Native GPUI drawing, registry observation, executor attachment and persistent
settings I/O remain integration work. Tests exercise the translated decisions,
settings mutations, callback cleanup and task cancellation. Original-allocation
comparisons, exact owner counts and Weak expiry checks cover shared constructor
inputs through matching and destruction; imported fixtures check consumed-name
and consumed-task rejection and an independently retained rendered label.
