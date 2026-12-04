module mermaid

// Original production comments, retained with source locations for audit.
// Rust line 22: Per scroll tick, zoom changes by 10 percentage points, regardless of how
// Rust line 23: large a delta the platform reports for the tick.
// Rust line 25: How many pixels of precise (trackpad) scroll make up one zoom tick.
// Rust line 49: The previous raster shown while `render_image` is pending, along with
// Rust line 50: the scale it was rasterized at, so it can be displayed at the same
// Rust line 51: logical size as the raster that will replace it.
// Rust line 53: The scale, relative to the diagram's natural size, that `render_image`
// Rust line 54: was (or is being) rasterized at.
// Rust line 107: The cache is keyed by contents, so duplicate diagrams share
// Rust line 108: one entry; if duplicates have different zooms, the zoom of
// Rust line 109: the first occurrence wins.
// Rust line 143: The natural (zoom 1.0) logical size of a diagram, if any raster of it
// Rust line 144: is available to recover the size from.
// Rust line 159: Re-rasterizes a single cached diagram at exactly the scale it is
// Rust line 160: displayed at (`zoom` times its natural size), reusing the cached
// Rust line 161: parsed SVG so that neither mermaid layout nor SVG parsing is re-run.
// Rust line 162: No-ops if the entry is already rasterized at the target scale, or if
// Rust line 163: it's still mid-render or failed to render.
// Rust line 180: The old render image lives on as the new entry's fallback, so it
// Rust line 181: must not be dropped here; the old fallback is no longer painted.
// Rust line 182: If the old raster is still pending, keep showing the previous
// Rust line 183: fallback so the diagram doesn't disappear mid-zoom.
// Rust line 307: The fallback will no longer be painted now that the real render
// Rust line 308: is available, so its GPU texture can be released.
// Rust line 415: We deliberately block rendering of some diagram types, even though `merman`
// Rust line 416: supports them, because we have not yet written custom CSS to ensure text is
// Rust line 417: readable.
// Rust line 419: If updating this list, also update the system prompt!
// Rust line 496: The natural (zoom 1.0, unfitted) logical size of a diagram, recovered from
// Rust line 497: one of its rasters.
// Rust line 498: 
// Rust line 499: Mermaid rasters always come from `SvgRenderer::render_parsed`, whose images
// Rust line 500: have a device scale of [`SMOOTH_SVG_SCALE_FACTOR`]; dividing by it and by
// Rust line 501: the scale the raster was made at recovers the natural size, regardless of
// Rust line 502: which raster is currently cached.
// Rust line 519: The number of zoom ticks represented by a scroll-wheel event.
// Rust line 520: 
// Rust line 521: A discrete wheel notch arrives as one `Lines` event whose magnitude varies
// Rust line 522: by platform and device (1 or 3 lines are both common), so the delta is
// Rust line 523: clamped to a single tick: every notch is exactly one step. Precise (pixel)
// Rust line 524: deltas from trackpads arrive as many small events, each contributing a
// Rust line 525: fractional tick, so a gesture zooms smoothly at the same overall rate.
// Rust line 551: Only notify when the zoom actually changed. A no-op zoom (e.g.
// Rust line 552: clamped at the min/max) must not pause tail-following, since that
// Rust line 553: would disable following while still at the bottom.
// Rust line 631: Render failed — show the source code without tabs
// Rust line 646: Still rendering
// Rust line 661: The fallback is the prior raster shown at the new size while
// Rust line 662: the sharper one renders; keep it static so swapping rasters
// Rust line 663: (e.g. on zoom) is seamless rather than flashing.
// Rust line 703: No fallback — show the code so the user has something to look at
// Rust line 735: The horizontal scroll container wrapping a mermaid raster. The element id
// Rust line 736: and the [`ScrollHandle`] identity are both stable per source offset so the
// Rust line 737: scroll position survives raster swaps and re-rasters. Diagrams keep their
// Rust line 738: natural (zoomed) size and scroll instead of being crushed via max_w_full
// Rust line 739: (#61051).
// Rust line 755: Without this, gpui maps vertical wheel deltas onto the x axis for
// Rust line 756: x-only scroll containers (see `paint_scroll_listener` in gpui's div),
// Rust line 757: hijacking plain vertical scrolls. Restricting to the actual axis lets
// Rust line 758: vertical deltas propagate to the surrounding view, and means a
// Rust line 759: ctrl+vertical-scroll (zoom gesture) never moves this container either,
// Rust line 760: since its delta.x is zero.
// Rust line 772: Always show the scrollbar (rather than autohiding) so it's clear a
// Rust line 773: zoomed diagram can be scrolled. It only appears when the content
// Rust line 774: actually overflows, since the thumb isn't drawn when there's nothing to
// Rust line 775: scroll.
// Rust line 844: The overlay controls anchored to the top-right corner of a diagram: an
// Rust line 845: optional "Zoom NNN%" readout with a reset button (shown only while zoomed
// Rust line 846: away from the natural size) followed by the hover-revealed copy button.
// Rust line 870: A "Zoom NNN%" readout paired with a reset button, styled like the adjacent
// Rust line 871: copy button. Shown only while the diagram is zoomed away from its natural
// Rust line 872: size, so it doubles as an affordance that the zoom can be reset.
