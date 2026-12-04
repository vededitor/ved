# Task template translation

Source: `crates/task/src/task_template.rs`, rank 312, revision
`1ee5d079e0c70319134f3579db345be210b808bb`.

All 11 production functions and 79 production comment tokens are represented.
Inline tests are excluded from the source inventory. Nineteen focused V behavior groups
cover resolution, borrowing, defaults, shell expansion, Unicode truncation, task IDs,
wire defaults, original JSON member validation, Unicode variable names/whitespace, and schema generation.

## Ownership and integration boundaries

`TaskTemplate`, `TaskContext`, `Shell`, `ResolvedTask`, and terminal descriptions own
strings, arrays and maps. Read operations borrow their receivers and arguments.
Resolved tasks explicitly clone retained input fields and move new output fields;
they remain valid after the input template and context are dropped. No raw pointers,
manual frees or disabled ownership checks are used.

The public map substitution function returns `VariableMap implements Owned`,
with borrowed queries and explicit cloning. This wrapper preserves Rust's moved
HashMap result: the current compiler does not move-track every standalone map
returned through a function. Internal maps stay within owning aggregates or
scoped immutable borrows. The wrapper's move rejection is checked separately.

The external `task.rs`, `util::shell`, and `zed_actions` value types have local typed
adapters in `types.v`. Task variable map keys are their canonical `VariableName`
display strings. Terminal execution is outside this source and is not simulated.

The shellexpand adapter implements variable scanning, escaped dollars, unbalanced
braces, Unicode names, ordinary environment references and shell `:-` defaults.
The source's separate `:default` handling stays in the substitution function.
The util truncation adapter counts Unicode characters and retains the final 15.

The JSON adapter preserves serde field order, null fields, derived defaults,
nonempty tags, the task hook alias, externally tagged shell/debug request variants,
and SHA-256 hashing. Maps retain their native iteration order, as Rust HashMap
serialization does; IDs are stable within the V implementation, but are not promised
to equal Rust IDs for maps with different iteration order. The checked-in schema
provides draft 2019-09 validation, unknown-field denial and root trailing commas.
Its JSON string is the local `serde_json::Value` boundary, without a schemars runtime.


JSON decoding inspects the original input ranges before converting any object into
a map. It rejects duplicate recognized task, shell-argument, and attach-request
fields, including escaped spellings of the same key, and duplicate enum tags.
Duplicate ignored fields and duplicate environment HashMap keys remain valid;
HashMap values keep the last occurrence. Explicit null args/env/tags/hooks and
shell argument arrays are rejected rather than treated as missing defaults.
Optional cwd still accepts null. Derived struct positional arrays are accepted
in source field order, including task templates, shell argument records, and
attach requests. Missing trailing fields retain their serde defaults; missing
required fields and excess positions are rejected without losing nested raw keys.
Externally tagged unit variants accept both their string form and a single-key
object with a null payload. Attach requests require a non-null u32 process_id.
The pinned non_empty_string_vec helper accepts an empty tags array but rejects
empty tag strings; the generated schema's minItems constraint is intentionally
stricter than this runtime deserializer. Ten focused JSON regression groups
exercise these contracts separately from the resolution and Unicode suites.
