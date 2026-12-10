// SPDX-License-Identifier: GPL-3.0-or-later
// Original comment provenance; adapted logic comments are beside the V implementation.
module mermaidcore

// crates/mermaid_render/src/mermaid_render.rs:1
// for a very big json! macro

// crates/mermaid_render/src/mermaid_render.rs:4
//! Crate for rendering Mermaid diagram strings to SVG strings.

// crates/mermaid_render/src/mermaid_render.rs:5
//!

// crates/mermaid_render/src/mermaid_render.rs:6
//! The entrypoint to this crate is [`render_to_svg`].

// crates/mermaid_render/src/mermaid_render.rs:7
//!

// crates/mermaid_render/src/mermaid_render.rs:8
//! It takes a `&str` and a [`MermaidTheme`]. The output is an SVG with the

// crates/mermaid_render/src/mermaid_render.rs:9
//! following properties:

// crates/mermaid_render/src/mermaid_render.rs:10
//! - The style matches the provided theme

// crates/mermaid_render/src/mermaid_render.rs:11
//! - Nodes are given accent colors, even if none are provided in the mermaid

// crates/mermaid_render/src/mermaid_render.rs:12
//!   source.

// crates/mermaid_render/src/mermaid_render.rs:13
//! - The SVG has been tweaked based on the assumption that it will be rasterized

// crates/mermaid_render/src/mermaid_render.rs:14
//!   using `usvg`/`resvg`. Some bugs/quirks of `usvg`/`resvg` are accounted for

// crates/mermaid_render/src/mermaid_render.rs:15
//!   in this crate.

// crates/mermaid_render/src/mermaid_render.rs:16
//!

// crates/mermaid_render/src/mermaid_render.rs:17
//! This module uses the [`merman`] crate for rendering, rather than

// crates/mermaid_render/src/mermaid_render.rs:18
//! `mermaid-rs`, which was used in the previous implementation of mermaid

// crates/mermaid_render/src/mermaid_render.rs:19
//! rendering in Zed.

// crates/mermaid_render/src/mermaid_render.rs:20
//!

// crates/mermaid_render/src/mermaid_render.rs:21
//! Historically, this crate also carried generic `usvg`/`resvg` cleanup for SVG

// crates/mermaid_render/src/mermaid_render.rs:22
//! constructs that merman's parity output could emit, such as HTML labels in

// crates/mermaid_render/src/mermaid_render.rs:23
//! `<foreignObject>` and CSS/attribute forms that rasterizers do not handle.

// crates/mermaid_render/src/mermaid_render.rs:24
//! Since merman 0.6, that generic cleanup is exposed as merman's raster-safe SVG

// crates/mermaid_render/src/mermaid_render.rs:25
//! pipeline. Zed opts into that pipeline during rendering, then keeps

// crates/mermaid_render/src/mermaid_render.rs:26
//! editor-specific theme and accent color rules in this crate.

// crates/mermaid_render/src/mermaid_render.rs:27
//!

// crates/mermaid_render/src/mermaid_render.rs:28
//! The [`render_to_svg`] function operates in two stages:

// crates/mermaid_render/src/mermaid_render.rs:29
//! - [`render`] the mermaid text to raster-safe SVG using [`merman`].

// crates/mermaid_render/src/mermaid_render.rs:30
//! - [`postprocess`] the SVG to add Zed theme and accent styling.

// crates/mermaid_render/src/mermaid_render.rs:31
//!

// crates/mermaid_render/src/mermaid_render.rs:32
//! Zed's postprocessing is split up into stages. We parse the generated SVG

// crates/mermaid_render/src/mermaid_render.rs:33
//! using [`quick_xml`], which produces an iterator of

// crates/mermaid_render/src/mermaid_render.rs:34
//! [`Event<'_>`](quick_xml::events::Event)s. This iterator is then repeatedly

// crates/mermaid_render/src/mermaid_render.rs:35
//! transformed, and finally collected back into an SVG string.

// crates/mermaid_render/src/mermaid_render.rs:36
//!

// crates/mermaid_render/src/mermaid_render.rs:37
//! This approach:

// crates/mermaid_render/src/mermaid_render.rs:38
//! - Avoids doing multiple expensive string insertions.

// crates/mermaid_render/src/mermaid_render.rs:39
//! - Avoids parsing the SVG multiple times (without needing to put all the

// crates/mermaid_render/src/mermaid_render.rs:40
//!   logic in one huge function).

// crates/mermaid_render/src/mermaid_render.rs:41
//! - But is quite a bit more complex.

// crates/mermaid_render/src/mermaid_render.rs:42
//!

// crates/mermaid_render/src/mermaid_render.rs:43
//! I think this complexity is justified because of the drastic performance

// crates/mermaid_render/src/mermaid_render.rs:44
//! impact, as well as the low-risk nature; this code cannot panic, and errors

// crates/mermaid_render/src/mermaid_render.rs:45
//! in the output just produce weird-looking diagrams.

// crates/mermaid_render/src/mermaid_render.rs:46
//!

// crates/mermaid_render/src/mermaid_render.rs:47
//! ## Color handling

// crates/mermaid_render/src/mermaid_render.rs:48
//!

// crates/mermaid_render/src/mermaid_render.rs:49
//! We try to match the users theme, and also apply accent colors to diagrams to

// crates/mermaid_render/src/mermaid_render.rs:50
//! make them more visually interesting. Accent colors are derived from the

// crates/mermaid_render/src/mermaid_render.rs:51
//! `player_colors` in the Zed theme.

// crates/mermaid_render/src/mermaid_render.rs:52
//!

// crates/mermaid_render/src/mermaid_render.rs:53
//! There are three parts to color handling:

// crates/mermaid_render/src/mermaid_render.rs:54
//!

// crates/mermaid_render/src/mermaid_render.rs:55
//! 1. A [`merman::MermaidConfig`] is passed when initially rendering the

// crates/mermaid_render/src/mermaid_render.rs:56
//!    diagram. This sets most "normal" colors (background, text, etc.). However,

// crates/mermaid_render/src/mermaid_render.rs:57
//!    it's not possible to color nodes individually, and not all parts of the

// crates/mermaid_render/src/mermaid_render.rs:58
//!    diagrams are correctly themed.

// crates/mermaid_render/src/mermaid_render.rs:59
//! 2. `postprocess::accent_colors` injects custom CSS classes (e.g.

// crates/mermaid_render/src/mermaid_render.rs:60
//!    `zed-accent-0`) to specific elements, based on the diagram type and

// crates/mermaid_render/src/mermaid_render.rs:61
//!    node.

// crates/mermaid_render/src/mermaid_render.rs:62
//! 3. `postprocess::inject_css` injects CSS rules for the classes applied by

// crates/mermaid_render/src/mermaid_render.rs:63
//!    `accent_colors`

// crates/mermaid_render/src/mermaid_render.rs:107
/// Default theme for testing.

// crates/mermaid_render/src/mermaid_render.rs:156
/// Formats a color as a CSS hex color for embedding in SVG/CSS.

// crates/mermaid_render/src/mermaid_render.rs:157
///

// crates/mermaid_render/src/mermaid_render.rs:158
/// Emits `#rrggbb` for fully opaque colors and `#rrggbbaa` when the input

// crates/mermaid_render/src/mermaid_render.rs:159
/// has any transparency, so translucent theme colors (e.g. `ghost_element_hover`

// crates/mermaid_render/src/mermaid_render.rs:160
/// from Zed's UI palette) round-trip without silently losing their alpha.

// crates/mermaid_render/src/mermaid_render.rs:176
/// See the [module-level docs][crate] for more info.

