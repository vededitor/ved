# List item translation

`uilistitem` preserves rank 575's complete builders, rendering decisions and
preview groups. The result separates outer and inner styles so inset indentation,
focus borders, dock-side borders, selected backgrounds, outlines, clipping and
rounding follow the same branch order as the source. It also carries all children,
start/end/hover slots, disclosure state, accessibility and pointer behavior.

Boxed callbacks use the existing owning `buttonlike.Callback`; shared disclosure
callbacks use real Arc owners. Consuming builders and render transfer the item
and its callback captures. Disabled items filter primary click handlers while
retaining hover, secondary-mouse and disclosure behavior, as the source does.

`RenderedListItem`, `Theme` and `ListRuntime` are typed native integration
boundaries. The theme adds the selected ghost background missing from the older
`buttonlike.Theme` adapter. A GPUI host must render the style/content metadata,
apply hover-slot swaps and disclosure positioning, and forward events through
`ListRuntime`. It must report accessibility on the inner actionable node.
