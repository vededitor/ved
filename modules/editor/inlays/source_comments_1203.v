module inlays

// Source-comment reference for rank 1203.
// Upstream: crates/editor/src/inlays.rs
// Revision: 1ee5d079e0c70319134f3579db345be210b808bb
// Original prose retained as V comments for review. Rust examples, if present,
// are references, not executable V; implementation adaptations are in the port.

// L1: The logic, responsible for managing [`Inlay`]s in the editor.
// L2:
// L3: Inlays are "not real" text that gets mixed into the "real" buffer's text.
// L4: They are attached to a certain [`Anchor`], and display certain contents (usually, strings)
// L5: between real text around that anchor.
// L6:
// L7: Inlay examples in Zed:
// L8: * inlay hints, received from LSP
// L9: * inline values, shown in the debugger
// L10: * inline predictions, showing the Zeta/Copilot/etc. predictions
// L11: * document color values, if configured to be displayed as inlays
// L12: * ... anything else, potentially.
// L13:
// L14: Editor uses [`crate::DisplayMap`] and [`crate::display_map::InlayMap`] to manage what's rendered inside the editor, using
// L15: [`InlaySplice`] to update this state.
// L17: Logic, related to managing LSP inlay hint inlays.
// L29: A splice to send into the `inlay_map` for updating the visible inlays on the screen.
// L30: "Visible" inlays may not be displayed in the buffer right away, but those are ready to be displayed on further buffer scroll, pane item activations, etc. right away without additional LSP queries or settings changes.
// L31: The data in the cache is never used directly for displaying inlays on the screen, to avoid races with updates from LSP queries and sync overhead.
// L32: Splice is picked to help avoid extra hint flickering and "jumps" on the screen.
// L48: TODO this could be an ExcerptAnchor
// L152: Modify which hints are displayed in the editor.
