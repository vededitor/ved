module mermaidaccentcolors

// Original production comment tokens, including Rust intra-doc links.
/*
//! Injects CSS classes to set accent colors. Mermaid broadly speaking does not
//! provide a mechanism to color individual nodes. A few diagram types support
//! `:::my-css-class` on nodes, but most don't.
//!
//! [`inject_css`](super::inject_css) then injects CSS rules for the classes
//! that this module injects.
// The path data starts with `M x,y ...`; the y coordinate is the second
// whitespace/comma-separated token.
// These arrays are basically just optimized versions of `format!("zed-accent-{i}")`
/// Wraps [`add_class`] and preserves the `Start`/`Empty` variant of the original event.
/// Adds a CSS class to an element, preserving any existing classes.
/// The accent inherited by nested text, even when the group has no layout geometry.
/// Whether this group called `NodeTracker::start_node` and must be finished later.
// merman's fallback overlay groups intentionally preserve source classes such
// as `node` and `section-*` so host CSS can style fallback text. They are not
// layout nodes though, so accent tracking must not count them as new nodes.
/// Different diagrams require different state when computing accent colors.
/// Before we have identified the diagram type
/// Diagram type doesn't require injecting classes.
// Only a real opening tag increases nesting depth. Self-closing `<g/>`
// elements have no matching `</g>`, so counting them would leave
// `plot_depth` permanently inflated and `in_plot` stuck on.
*/
