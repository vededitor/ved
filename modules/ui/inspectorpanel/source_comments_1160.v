module inspectorpanel

// Source comments: crates/inspector_ui/src/inspector.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L19: This is deferred to avoid double lease due to window already being updated.
// L28: Project used for editor buffers with LSP support
// L109: For unknown reasons, for some elements the path is absolute.
// L111: Resolve the checkout at runtime rather than baking it in at build time
// L112: (which corgi rejects, and which would be wrong in any other worktree).
