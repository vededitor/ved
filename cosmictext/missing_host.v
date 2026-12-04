module cosmictext

import sync.arc

pub fn (mut _ MissingHost) new_context(system_fonts bool, locale &string) !NativeContext { return error('missing cosmictext dependency: Host.new_context') }
pub fn (mut _ MissingHost) faces(context &NativeContext) ![]FaceInfo { return error('missing cosmictext dependency: Host.faces') }
pub fn (mut _ MissingHost) face(context &NativeContext, id u64) !OptionalFace { return error('missing cosmictext dependency: Host.face') }
pub fn (mut _ MissingHost) load_font_source(context &NativeContext, bytes []u8) ! { return error('missing cosmictext dependency: Host.load_font_source') }
pub fn (mut _ MissingHost) font_name_with_fallbacks(name &string, system_fallback &string) !string { return error('missing cosmictext dependency: Host.font_name_with_fallbacks') }
pub fn (mut _ MissingHost) get_font(context &NativeContext, id u64, weight u16) !arc.Arc[cosmictext.NativeFont] { return error('missing cosmictext dependency: Host.get_font') }
pub fn (mut _ MissingHost) get_font_matches(context &NativeContext, attributes &Attributes) ! { return error('missing cosmictext dependency: Host.get_font_matches') }
pub fn (mut _ MissingHost) metrics(font &NativeFont) !SwashMetrics { return error('missing cosmictext dependency: Host.metrics') }
pub fn (mut _ MissingHost) glyph_advance(font &NativeFont, glyph u16) !Size { return error('missing cosmictext dependency: Host.glyph_advance') }
pub fn (mut _ MissingHost) glyph_id(font &NativeFont, character rune) !u16 { return error('missing cosmictext dependency: Host.glyph_id') }
pub fn (mut _ MissingHost) render(context &NativeContext, font &NativeFont, request RenderRequest) !GlyphImage { return error('missing cosmictext dependency: Host.render') }
pub fn (mut _ MissingHost) shape_line(context &NativeContext, text &string, attributes &[]AttributeSpan, request ShapeRequest) ![]CosmicLayoutLine { return error('missing cosmictext dependency: Host.shape_line') }
pub fn (mut _ MissingHost) grapheme_ranges(text &string) ![]ByteRange { return error('missing cosmictext dependency: Host.grapheme_ranges') }
pub fn (mut _ MissingHost) bidi_paragraph_separator(character rune) !bool { return error('missing cosmictext dependency: Host.bidi_paragraph_separator') }
pub fn (mut _ MissingHost) fontkit_find_best_match(candidates &[]FontProperties, desired &FontProperties) !int { return error('missing cosmictext dependency: Host.fontkit_find_best_match') }
pub fn (mut _ MissingHost) log_event(level LogLevel, message string) { eprintln('[${level}] ${message}') }
