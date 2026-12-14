module canvastext

// Original source prose, retained for translation review (rank 1128).
// crates/gpui_web/src/canvas_text.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L33: Every rasterized glyph is read back for upload into GPUI's atlas.
// L52: An invalid CSS font assignment is ignored by Canvas. Reset first so
// L53: it cannot accidentally inherit the preceding request's font.
// L59: web-sys does not expose direction on the offscreen 2D context.
// L151: Shrink before growing so intermediate canvas sizes obey the pixel cap.
