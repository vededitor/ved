module draftpromptstore

// Source-comment reference for rank 1098.
// Upstream: crates/agent_ui/src/draft_prompt_store.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L1: Per-thread draft prompt persistence and display label rendering.
// L2:
// L3: Drafts are persisted in the thread metadata store with `session_id: None`,
// L4: but their unsent prompt text is kept separately here so we don't have to
// L5: plumb draft-prompt storage through the native agent's thread database.
// L6:
// L7: The display-label helpers ([`display_label_for_draft`] and friends) live
// L8: alongside the storage so the sidebar's preview rendering can't drift from
// L9: the format we persist.
// L27: Maximum length (in characters) of a draft label rendered in the sidebar.
// L95: Rewrites `[@Something](scheme://...)` mention links as `@Something` so the
// L96: sidebar's draft-title preview doesn't show raw markdown link syntax.
// L120: Collapses whitespace and truncates raw editor text for display as a draft
// L121: label in the sidebar.
// L135: Renders a draft thread's display label for sidebar rows and similar
// L136: preview UI.
// L137:
// L138: Prefers the live message editor's text (when the thread's
// L139: `ConversationView` is loaded in the workspace's `AgentPanel`), and
// L140: otherwise falls back to the persisted draft prompt in the kvp store so
// L141: drafts restored from disk — but not yet opened — still show a meaningful
// L142: title instead of the generic default.
// L192: Simple mention link.
// L198: Multiple mention links on one line.
// L204: Plain text without mentions is preserved.
// L210: Broken syntax (no closing bracket) is left alone.
// L216: Non-`@` markdown links are not touched.
// L222: Empty input.
