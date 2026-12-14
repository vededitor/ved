module editordocumentlinks

// Original source prose, retained for translation review (rank 1157).
// crates/editor/src/document_links.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L81: Returns a task yielding the resolved document links covering `position`
// L82: in `buffer`, paired with the language server that owns each link.
// L83: Resolution is deduplicated through `LspStore`'s per-`(server_id,
// L84: link_id)` `Shared` task; the editor's mirror is updated when the
// L85: resolves complete so subsequent renders/hovers find resolved data
// L86: without re-issuing requests.
// L87:
// L88: Returns `None` when nothing is cached at `position` so callers can skip
// L89: spawning anything.
// L129: Cache no longer holds the link (likely a version
// L130: bump between the mirror snapshot and now); skip.
