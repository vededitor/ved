module gpuiarena

// Verbatim production source comments; Rust source lines are recorded in the map.
// SAFETY: This succeeded during allocation.
// this only fails if chunk_size is unreasonably huge
// Compute the allocation bounds in integer address space so that the
// bounds check happens before any pointer offsetting. Offsetting a
// pointer past the end of its allocation is undefined behavior even if
// the result is never dereferenced (as happens on the chunk-spill
// path), so `ptr::add` cannot be used until we know the result stays
// in bounds. `checked_add` also handles the documented case where
// `align_offset` returns `usize::MAX`.
/// Marks the start of a scope (e.g. a window draw) whose allocations must stay
/// live until the scope ends, even if `clear` is called by a nested scope in
/// the meantime.
/// Ends the innermost scope started with `begin_scope`.
///
/// Panics if no scope is active: an unbalanced `end_scope` would let `clear`
/// run while an enclosing scope still references arena memory, which is
/// exactly the use-after-free this bookkeeping exists to prevent, so failing
/// loudly here is preferable.
/// Drops all allocations and resets the arena, unless a scope is still active.
///
/// When a draw triggers a nested draw (e.g. re-entrant window procedure
/// invocations on Windows, or opening a window from within a draw), the nested
/// draw's clear must not free memory the outer draw still references, so it is
/// deferred: the outer draw's own clear will drop both draws' allocations.
