module cosmictext

// Retained production comments from crates/gpui_wgpu/src/cosmic_text_system.rs.
// Line numbers refer to the pinned Rust revision.

// Rust L54
/// Contains all already loaded fonts, including all faces. Indexed by `FontId`.

// Rust L57
/// Caches the `FontId`s associated with a specific family to avoid iterating the font database

// Rust L58
/// for every font face in a family.

// Rust L68
/// resolved at load time so `layout_line` shares one chain across faces.

// Rust L69
/// `Arc` keeps clone cheap on the per-run hot path.

// Rust L95
/// Returns the selected face's weight and style, which may differ from the request.

// Rust L118
/// Builds reports for unresolved source indices after an outer text system

// Rust L119
/// has applied its own fallback.

// Rust L351
// recurse with `fallbacks = None` so a fallback family cannot pull in

// Rust L352
// another chain. missing fallback families are dropped so a typo in

// Rust L353
// settings still lets the primary family load.

// Rust L414
// HACK: To let the storybook run and render Windows caption icons. We should actually do better font fallback.

// Rust L416
// NOTE: Segoe fluent icons postscript name is inconsistent

// Rust L420
// This only decides whether a face can be a primary font. The

// Rust L421
// editor measures layout with the width of 'm' and would panic

// Rust L422
// without it.

// Rust L423
//

// Rust L424
// Don't remove the face from the font database. Arabic, Devanagari

// Rust L425
// and emoji fonts often have no Latin glyphs, and they are exactly

// Rust L426
// what cosmic-text falls back to when the primary font lacks a

// Rust L427
// glyph.

// Rust L494
// Convert from RGBA to BGRA.

// Rust L502
// We must always return RGBA data when subpixel rendering is requested.

// Rust L544
// There seems to be a bug in Swash where the B and R values are swapped.

// Rust L558
/// This is used when cosmic_text has chosen a fallback font instead of using the requested

// Rust L559
/// font, typically to handle some unicode characters. When this happens, `loaded_fonts` may not

// Rust L560
/// yet have an entry for this fallback font, and so one is added.

// Rust L561
///

// Rust L562
/// Note that callers shouldn't use this `FontId` somewhere that will retrieve the corresponding

// Rust L563
/// `LoadedFont.features`, as it will have an arbitrarily chosen or empty value. The only

// Rust L564
/// current use of this field is for the *input* of `layout_line`, and so it's fine to use

// Rust L565
/// `font_id_for_cosmic_id` when computing the *output* of `layout_line`.

// Rust L758
// We do our own wrapping

// Rust L811
// HACK: Prevent crash caused by variation selectors.

// Rust L1041
/// one contiguous slice of a `FontRun` that maps to a single slot. `slot` is

// Rust L1042
/// `None` for the primary font and `Some(ix)` for `fallback_chain[ix]`.

// Rust L1051
/// walks `text[run_offset..run_offset + run_len]` and groups codepoints into

// Rust L1052
/// spans. inheriting codepoints stay in the current span so shaping clusters

// Rust L1053
/// like emoji zwj sequences and combining marks are not torn apart.

// Rust L1205
// TODO: Include other common emoji fonts
