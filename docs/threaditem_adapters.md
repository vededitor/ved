# Thread item translation (rank 329)

All 32 production functions from the pinned `thread_item.rs` map to the `threaditem` module, including all 19 component preview examples. Exact source comments are retained in `source_comments.v` and the source map.

`ThreadItem` is a consuming V builder. Render consumes it and transfers native callback owners into its returned tree and releases its project-path Arc after extracting metadata. `title_view` is an explicit lifetime-bound borrow. The project path owner is a real `sync.arc.Arc[Paths]`; callback `Drop` invokes the supplied native release function. Immutable SharedString content is represented by owned V string snapshots; mutations cannot alias.

GPUI drawing primitives, event dispatch and theme access are typed boundary adapters in `ui.v`. The returned tree retains every layout setting, icon/title/status decision, animation specification, gradient blend input, tooltip, metadata separator and event listener. A native renderer must interpret the tree. Blend inputs are retained in order for GPUI compositing; this module does not approximate HSLA blending. `Runtime` invokes the supplied native click/hover handler IDs. Action-padding mouse-down stops propagation exactly at its child wrapper. The typed callback owner is the external service placeholder; source-local render behavior is executable V.

The filesystem adapter supplies `PathBuf::file_name` behavior using platform path separators and UTF-8 filtering. Main worktrees are excluded; linked worktrees with neither name nor branch are also excluded. Missing added/removed counts become zero only when at least one diff count exists.

Focused tests exercise status/icon precedence, title and transparent-window fallbacks, metadata ordering, path filtering, diff defaults, action propagation, callback transfer, focused styles, all previews, and shared ownership. The two rejection fixtures exercise consumed-builder reuse and a title borrow escaping its owner; the positive fixture imports the public module and retains an independent path Arc.
