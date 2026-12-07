# Editor signature-help adapters

All source-local selection and bracket transitions, quote filtering, toggle behavior, cancellation, delayed response application, first-provider selection, syntax-highlight combination, parameter documentation selection, active-signature clamping, popover state and rendering branches are translated. The buffer adapter supplies innermost bracket candidates and UTF-8 bytes; cursor offsets are already resolved from external anchors.

Missing LSP/executor integration is an explicit task boundary: `requests` records the immediately dispatched request, `complete_signature_help` accepts its response after the configured clock deadline, and stale IDs are rejected. Task owners cancel on destruction; atomic shared status handles expose cancellation/completion without keeping the task alive. Markdown and signature labels use real shared `sync.arc.Arc` ownership. Mutable popover access occurs inside a scoped visit to the actual state.

`RenderedPopover` specifies the native scroll view, dimensions, text styling, highlights, documentation order, controls/actions, tooltips and event-propagation suppression. Markdown URL clicks are delegated to the external workspace URL opener, and Previous/Next actions to the existing editor action handlers; these are integration boundaries rather than newly invented navigation logic.

## Mutable popover access

The current unmodified compiler accepts an invalid escape through an optional
returned mutable reference. `popover_mut` therefore takes a typed `PopoverUpdate`
visitor and returns a boolean indicating whether a shown popover was visited.
Its `apply` method receives exclusive mutable access only for the call, and writes
through to the stored popover. An absent popover returns false without calling
the visitor. This adapts the Rust `Option<&mut SignatureHelpPopover>` API while
preserving conditional mutable access and avoiding a dangling returned pointer.
Tests verify hidden/shown branches, write-through updates and imported use.
