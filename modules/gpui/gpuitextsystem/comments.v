module gpuitextsystem

// Original documentation and inline comments preserved from the pinned source.
/// An opaque identifier for a specific font.
/// An opaque identifier for a specific font family.
/// Number of subpixel glyph variants along the X axis.
/// Number of subpixel glyph variants along the Y axis.
// Leave enough room below the underline for its stroke while keeping it below the baseline.
/// Returns the vertical offset used to paint an underline within a line.
/// The spacing behavior required of a fallback font.
/// A proportionally spaced fallback font.
/// A fixed-width fallback font.
/// A grapheme cluster that could not be represented by any available font.
/// Creates a missing-glyph report.
/// Returns the unresolved grapheme cluster.
/// Returns the spacing behavior required of a fallback font.
/// Accepts missing glyphs detected by a platform text system.
/// Reports grapheme clusters that exhausted font fallback.
/// Collects missing-glyph reports without invoking application code during layout.
// Repetitions within a line must not fill the queue before its other
// missing glyphs. Cross-report deduplication belongs to the receiver.
/// Receives batches of grapheme clusters that exhausted font fallback.
/// Waits until at least one new missing glyph has been observed.
///
/// # Errors
///
/// Returns [`async_channel::RecvError`] if the reporting channel is closed.
// A producer can keep refilling the queue with already-reported
// glyphs. Bound work per poll even when every report is filtered out.
/// The GPUI text rendering sub system.
/// Create a new TextSystem with the given platform text system.
// TODO: Remove this when Linux have implemented setting fallbacks.
// Windows
// Gnome (Ubuntu)
// Gnome 47
// Gnome
// KDE
// macOS, Windows
/// Get sorted, unique font family names available to the platform text system.
///
/// Includes fonts registered with [`Self::add_fonts`].
/// Add a font's data to the text system.
///
/// Cached font resolution and line layouts are invalidated after installation.
/// Layouts already in progress may complete against the previous font set.
/// Takes the receiver for missing-glyph reports.
///
/// Only one receiver is available for each text system. Returns `None` when
/// the receiver was already taken or another caller is taking it.
/// Get the Font for the Font Id.
/// Resolves the specified font, falling back to the default font stack if
/// the font fails to load.
///
/// # Panics
///
/// Panics if the font and none of the fallbacks can be resolved.
/// Prewarm any system font caches needed to shape text.
///
/// This may be expensive, so callers should generally invoke it on a
/// background executor. Missing entries are still populated on demand by
/// the normal shaping path.
/// Get the bounding box for the given font and font size.
/// A font's bounding box is the smallest rectangle that could enclose all glyphs
/// in the font. superimposed over one another.
/// Get the typographic bounds for the given character, in the given font and size.
/// Get the advance width for the given character, in the given font and size.
// Consider removing this?
/// Returns the shaped layout width of for the given character, in the given font and size.
/// Returns the width of an `em`.
///
/// Uses the width of the `m` character in the given font and size.
/// Returns the advance width of an `em`.
///
/// Uses the advance width of the `m` character in the given font and size.
/// Returns the width of an `ch`.
///
/// Uses the width of the `0` character in the given font and size.
/// Returns the advance width of an `ch`.
///
/// Uses the advance width of the `0` character in the given font and size.
/// Get the number of font size units per 'em square',
/// Per MDN: "an abstract square whose height is the intended distance between
/// lines of type in the same type size"
/// Get the height of a capital letter in the given font and size.
/// Get the height of the x character in the given font and size.
/// Get the recommended distance from the baseline for the given font
/// Get the recommended distance below the baseline for the given font,
/// in single spaced text.
/// Get the recommended baseline offset for the given font and line height.
/// Returns a handle to a line wrapper, for the given font and font size.
/// Get the rasterized size and location of a specific, rendered glyph.
/// Returns the dilation level to use for a glyph painted in the given color.
/// Returns the text rendering mode recommended by the platform for the given font and size.
/// The return value will never be [`TextRenderingMode::PlatformDefault`].
/// The GPUI text layout subsystem.
/// Create a new WindowTextSystem with the given TextSystem.
/// Changes whenever fonts are added, which can change how any text is shaped.
/// Shape the given line, at the given font_size, for painting to the screen.
/// Subsets of the line can be styled independently with the `runs` parameter.
///
/// Note that this method can only shape a single line of text. It will panic
/// if the text contains newlines. If you need to shape multiple lines of text,
/// use [`Self::shape_text`] instead.
/// Shape a multi line string of text, at the given font_size, for painting to the screen.
/// Subsets of the text can be styled independently with the `runs` parameter.
/// If `wrap_width` is provided, the line breaks will be adjusted to fit within the given width.
// Preserve the remainder of the run for the next line
// Skip `\n` character.
// Special case single lines to prevent allocating a sharedstring
/// Layout the given line of text, at the given font_size.
/// Subsets of the line can be styled independently with the `runs` parameter.
/// Generally, you should prefer to use [`Self::shape_line`] instead, which
/// can be painted directly.
// we do not consider differing background color relevant, as it does not affect glyphs
// && last_run.background_color == run.background_color
/// Returns the shaped layout width of for the given character, in the given font and size.
/// Returns the shaped layout width of an `em`.
/// A handle into the text system, which can be used to compute the wrapped layout of text
/// The degree of blackness or stroke thickness of a font. This value ranges from 100.0 to 900.0,
/// with 400.0 as normal.
/// Thin weight (100), the thinnest value.
/// Extra light weight (200).
/// Light weight (300).
/// Normal (400).
/// Medium weight (500, higher than normal).
/// Semibold weight (600).
/// Bold weight (700).
/// Extra-bold weight (800).
/// Black weight (900), the thickest value.
/// All of the font weights, in order from thinnest to thickest.
/// Allows italic or oblique faces to be selected.
/// A face that is neither italic not obliqued.
/// A form that is generally cursive in nature.
/// A typically-sloped version of the regular face.
/// A styled run of text, for use in [`crate::TextLayout`].
/// A number of utf8 bytes
/// The font to use for this run.
/// The color
/// The background color (if any)
/// The underline style (if any)
/// The strikethrough style (if any)
/// An identifier for a specific glyph, as returned by [`WindowTextSystem::layout_line`].
/// Parameters for rendering a glyph, used as cache keys for raster bounds.
///
/// This struct identifies a specific glyph rendering configuration including
/// font, size, subpixel positioning, and scale factor. It's used to look up
/// cached raster bounds and sprite atlas entries.
/// The configuration details for identifying a specific font.
/// The font family name.
///
/// The special name ".SystemUIFont" is used to identify the system UI font, which varies based on platform.
/// The font features to use.
/// The fallbacks fonts to use.
/// The font weight.
/// The font style.
/// Get a [`Font`] for a given name.
/// Set this Font to be bold
/// Set this Font to be italic
/// A struct for storing font metrics.
/// It is used to define the measurements of a typeface.
/// The number of font units that make up the "em square",
/// a scalable grid for determining the size of a typeface.
/// The vertical distance from the baseline of the font to the top of the glyph covers.
/// The vertical distance from the baseline of the font to the bottom of the glyph covers.
/// The recommended additional space to add between lines of type.
/// The suggested position of the underline.
/// The suggested thickness of the underline.
/// The height of a capital letter measured from the baseline of the font.
/// The height of a lowercase x.
/// The outer limits of the area that the font covers.
/// Corresponds to the xMin / xMax / yMin / yMax values in the OpenType `head` table
/// Returns the vertical distance from the baseline of the font to the top of the glyph covers in pixels.
/// Returns the vertical distance from the baseline of the font to the bottom of the glyph covers in pixels.
/// Returns the recommended additional space to add between lines of type in pixels.
/// Returns the suggested position of the underline in pixels.
/// Returns the suggested thickness of the underline in pixels.
/// Returns the height of a capital letter measured from the baseline of the font in pixels.
/// Returns the height of a lowercase x in pixels.
/// Returns the outer limits of the area that the font covers in pixels.
/// Maps well-known virtual font names to their concrete equivalents.
// Note: the "Zed Plex" fonts were deprecated as we are not allowed to use "Plex"
// in a derived font name. They are essentially indistinguishable from IBM Plex/Lilex,
// and so retained here for backward compatibility.
/// Like [`font_name_with_fallbacks`] but accepts and returns [`SharedString`] references.
// Note: the "Zed Plex" fonts were deprecated as we are not allowed to use "Plex"
// in a derived font name. They are essentially indistinguishable from IBM Plex/Lilex,
// and so retained here for backward compatibility.
