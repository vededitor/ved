# Path ownership and dependencies

The existing `pathcomponents` port supplies component iteration, Windows prefix parsing and styled pushing. This module implements every source-local function in the selected `path.rs`. The missing `RelPath::new` sibling boundary validates UTF-8, roots and traversal without native filesystem access.

`new_path` and `new_bytes` consume their input storage. `PathBuffer`, `PathView`, `ByteBuffer` and `BytesPath` retain immutable storage through real `sync.arc` owners. A returned component view retains the original allocation and byte bounds; `text()` or `as_bytes()` returns an independent owned copy. Concrete Drop implementations release every retained handle. Native tests confirm that a view survives destruction of its source handle and that Weak upgrade fails after the final view is dropped.

This conservatively extends Rust's borrowed-reference lifetime. The unmodified current V compiler accepts some moves of the owner while a returned raw/optional reference remains live, even with explicit lifetimes and Drop guards. Returning raw references would therefore expose dangling storage. The V API returns retained views instead, with no public raw-reference accessor. This is a documented ownership adaptation, not a claim of exact static Rust loan enforcement.

Unix byte conversion accepts arbitrary bytes, Windows checks WTF-8 and WebAssembly checks UTF-8. Source-local path component, suffix, normalization and joining algorithms are preserved. Source function/comment maps remain complete. Linux execution and both Unix/Windows lexical styles are validated; platform-specific builds are not claimed.
