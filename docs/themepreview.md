# Theme preview

The port implements all production methods, the new-workspace observer and open action,
focus sharing, item metadata, split behavior, all four overview layers, all seventeen text
color samples, contrast labels, every typography sample, palette tooltips, page navigation,
and the complete outer render structure. Page callbacks mutate the borrowed preview and
record the corresponding notification. A split creates a fresh Overview page and focus ID.

Focus handles use `sync.arc`. Rendered trees own their strings and captured tooltip values;
theme input is borrowed. Native theme data is supplied through `Theme`, including ordered
colors and the upstream color debug representation where exact native tooltip text is wanted.
`calculate_contrast_ratio` provides an HSL-to-sRGB relative-luminance adapter with the pinned
WCAG 2.0 helper's exact `0.03928` linearization cutoff.

`ApplicationHost` retains the detached new-workspace observer. `WorkspaceHost` registers the
open action and accepts an owned preview in the active pane. These interfaces and `Element`
are explicit placeholders for missing GPUI/workspace rendering and lifecycle services.
The adapter must draw the recorded styles and route page actions to `select_page`.

Behavior tests cover overview and typography content, navigation selection, contrast,
tooltip captures, focus identity, split reset, and observer/action registration. Imported
positive and negative controls verify shared focus retention and preview move checking.
