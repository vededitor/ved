module svganimationexample

// Original source prose, retained for translation review (rank 1086).
// crates/gpui/examples/svg_animation.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L3: Compares SVGs animated with [`Svg::with_timed_transformation`], which
// L4: moves them in the already painted scene, against the same SVGs animated by
// L5: re-rendering with `with_animation`. It shows spinners and pulsing rings.
// L6:
// L7: The header counts how many times the view has rendered. With the retained
// L8: scene the count stays put while the SVGs keep animating; when re-rendering
// L9: it climbs once per frame. Pass `--rerender` to start in that mode, and
// L10: `--max-fps <n>` to cap how often the retained scene is presented.
