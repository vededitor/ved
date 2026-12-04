module directwrite

// Retained production comments from crates/gpui_windows/src/direct_write.rs.
// Line numbers refer to the pinned Rust revision.

// Rust L73
// The `IDWriteInMemoryFontFileLoader` here is supported starting from

// Rust L74
// Windows 10 Creators Update, which consequently requires the entire

// Rust L75
// `DirectWriteTextSystem` to run on `win10 1703`+.

// Rust L229
// try updating system fonts and reselect

// Rust L423
// DirectWrite honors mandatory breaks even without wrapping. Keep each

// Rust L424
// separator at a segment's end so no subsequent text moves to a new baseline.

// Rust L679
// We rasterize into bitmaps, which outline rendering can't produce.

// Rust L719
// todo: support formats other than COLR

// Rust L896
// The output buffer expects RGBA data, so pad the alpha channel with zeros.

// Rust L1083
// Equal-length slices let the compiler drop the bounds checks in the loop below.

// Rust L1143
// Not `round()`, since SSE2 has no rounding instruction.

// Rust L1147
// These mirror the functions of the same names in `alpha_correction.hlsl`.

// Rust L1221
// No more clusters

// Rust L1226
// Find the end of current cluster (where glyph index changes)

// Rust L1236
// Calculate glyph count for this cluster

// Rust L1245
// Update state for next call

// Rust L1317
// This `cast()` action here should never fail since we are running on Win10+, and

// Rust L1318
// `IDWriteFontFace3` requires Win10

// Rust L1332
// in some circumstances, we might be getting served a FontFace that we did not create ourselves

// Rust L1333
// so create a new font from it and cache it accordingly. The usual culprit here seems to be Segoe UI Symbol

// Rust L1355
// Tabs have layout advances but no glyph advances. Keep invisible

// Rust L1356
// glyphs so LineLayout can map their byte indices to caret positions.

// Rust L1502
/// Interprets an optional DirectWrite array pointer as a slice, treating a

// Rust L1503
/// null pointer with a zero length as an empty slice. A null pointer with a

// Rust L1504
/// nonzero length fails with `null_error_message`.

// Rust L1505
///

// Rust L1506
/// # Safety

// Rust L1507
///

// Rust L1508
/// When `ptr` is non-null, the caller must guarantee that it points to a valid

// Rust L1509
/// array of at least `len` elements that outlives the returned slice.

// Rust L1627
// https://learn.microsoft.com/en-us/windows/win32/api/dwrite/ne-dwrite-dwrite_font_feature_tag

// Rust L1634
// All of these features are enabled by default by DirectWrite.

// Rust L1635
// If you want to (and can) peek into the source of DirectWrite

// Rust L1742
// https://learn.microsoft.com/en-us/windows/win32/uxguide/vis-fonts

// Rust L1743
// Segoe UI is the Windows font intended for user interface text strings.

// Rust L1754
// One would think that with newer DirectWrite method: IDWriteFontFace4::GetGlyphImageFormats

// Rust L1755
// but that doesn't seem to work for some glyphs, say ❤
