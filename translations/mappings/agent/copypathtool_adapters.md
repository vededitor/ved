# CopyPathTool translation boundaries

All four production functions are translated. `run` returns an owned deferred
`RunTask`; `execute` performs the Rust async body's local control flow. The task
owns its input source and cancellation identity and retains an actual
`sync.arc.Arc[Project]`. It can be dropped without starting work. Receiving an
input, policy lookup, path resolution, both sensitive-settings lookups, symlink
authorization precedence, global-skill handling, project entry lookup and
completion/cancellation/error formatting preserve source order and decisions.

`Runtime` explicitly names every missing sibling operation. Its synchronous
await boundary is where a native GPUI executor, filesystem, project entity,
permission UI and global skill manager must be connected. The two race methods
must await operation completion or user cancellation and dispose of the losing
future. `Project`, `FileSystem`, `GlobalSkillFiles` and `EventStream` carry host
identities; the runtime retains native service resources associated with them.
`UnavailableRuntime` denies before accessing files, and mutation placeholders
return explicit unavailable errors. `ReadyInput` provides an owning channel for
immediately available input. No port code performs actual filesystem operations.

Source-owned inputs, operation paths and deferred work move. The tool and its
project use real Arc shared ownership, with explicit Drop cleanup and Weak
expiry tests for early input failure. Runtime arguments borrow project and
permission data while live; operation requests transfer their paths. Markdown
inline code formatting uses the existing `utilmarkdown` translation. The move
tool additionally preserves skills-root rejection and same-parent rename titles
(native Unix path component semantics). Original production comments are
retained in `source_comments.v`.
