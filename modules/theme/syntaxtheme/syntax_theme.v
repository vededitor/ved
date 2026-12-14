// SPDX-License-Identifier: GPL-3.0-or-later
module syntaxtheme

import json2
import strconv
import sync.arc

// GPUI's highlight values contain scalar colors/decorations and remain Copy.
pub struct Hsla implements Copy {
pub:
	h f32
	s f32
	l f32
	a f32 = 1
}
pub enum FontStyle { normal italic oblique }
pub struct UnderlineStyle implements Copy {
pub:
	thickness f32
	color ?Hsla
	wavy bool
}
pub struct HighlightStyle implements Copy {
pub mut:
	color ?Hsla
	font_weight ?f32
	font_style ?FontStyle
	background_color ?Hsla
	underline ?UnderlineStyle
	strikethrough ?UnderlineStyle
	fade_out ?f32
}
pub struct NamedHighlight {
pub:
	name string
	style HighlightStyle
}
pub struct SyntaxTheme implements IClone, Drop {
mut:
	highlights []HighlightStyle
	capture_name_map map[string]int
	capture_names []string
	dropped bool
}
fn (mut theme SyntaxTheme) drop() {
	if theme.dropped { return }
	theme.dropped = true
	theme.capture_name_map.clear()
	for name in theme.capture_names { unsafe { name.free() } }
	unsafe { theme.capture_name_map.free(); theme.capture_names.free(); theme.highlights.free() }
}

pub struct Run implements Copy {
pub:
	start uint
	end uint
	highlight_id uint
}
pub struct ResolvedRun implements Copy {
pub:
	start uint
	end uint
	style HighlightStyle
}
pub struct ResolvedRuns['a] {
	theme &'a SyntaxTheme
	runs &'a []Run
mut:
	index int
}

pub fn new_theme(entries []NamedHighlight) SyntaxTheme {
	mut names := []string{cap:entries.len}
	mut highlights := []HighlightStyle{cap:entries.len}
	for entry in entries {
		names << entry.name.clone()
		highlights << entry.style
	}
	capture_name_map := create_capture_name_map(names)
	mut capture_names := capture_name_map.keys()
	capture_names.sort()
	return SyntaxTheme{highlights:highlights,capture_name_map:capture_name_map,capture_names:capture_names}
}

pub fn create_capture_name_map(highlights []string) map[string]int {
	mut names := map[string]int{}
	for index,name in highlights { names[name.clone()] = index }
	return names
}

pub fn (theme &'a SyntaxTheme) get['a](index uint) ?&'a HighlightStyle {
	if index >= uint(theme.highlights.len) { return none }
	return &theme.highlights[int(index)]
}

pub fn (theme &'a SyntaxTheme) resolve_runs['a](runs &'a []Run) ResolvedRuns['a] {
	return ResolvedRuns['a]{theme:theme,runs:runs}
}

pub fn (mut runs ResolvedRuns['a]) next['a]() ?ResolvedRun {
	for runs.index < runs.runs.len {
		run := (*runs.runs)[runs.index]
		runs.index++
		if style := runs.theme.get(run.highlight_id) { return ResolvedRun{start:run.start,end:run.end,style:*style} }
	}
	return none
}

pub fn (theme &SyntaxTheme) style_for_name(name &string) ?HighlightStyle {
	index := theme.capture_name_map[*name] or { return none }
	return theme.highlights[index]
}

pub fn (theme &'a SyntaxTheme) get_capture_name['a](index uint) ?&'a string {
	for i in 0..theme.capture_names.len {
		name := &theme.capture_names[i]
		if uint(theme.capture_name_map[*name]) == index { return &theme.capture_names[i] }
	}
	return none
}

pub fn (theme &SyntaxTheme) highlight_id(name &string) ?u32 {
	// Searching dotted ancestors from longest to shortest is the BTreeMap
	// reverse-prefix range in the source, including the exact dotted boundary.
	mut prefix := name.clone()
	for {
		if index := theme.capture_name_map[prefix] { return u32(index) }
		position := prefix.last_index('.') or { return none }
		prefix = prefix[..position]
	}
	return none
}

/// Returns a new [`Arc<SyntaxTheme>`] with the given syntax styles merged in.
pub fn merge(base arc.Arc[SyntaxTheme], user_syntax_styles []NamedHighlight) arc.Arc[SyntaxTheme] {
	if user_syntax_styles.len == 0 { return base }
	// V Arc exposes shared borrows rather than try_unwrap. This uses the source's
	// clone fallback for nonempty merges and consumes the incoming Arc normally.
	mut result := base.get().clone()
	for entry in user_syntax_styles {
		if index := result.capture_name_map[entry.name] {
			if index < result.highlights.len {
				mut existing := &result.highlights[index]
				if value := entry.style.color { existing.color = value }
				if value := entry.style.font_weight { existing.font_weight = value }
				if value := entry.style.font_style { existing.font_style = value }
				if value := entry.style.background_color { existing.background_color = value }
				if value := entry.style.underline { existing.underline = value }
				if value := entry.style.strikethrough { existing.strikethrough = value }
				if value := entry.style.fade_out { existing.fade_out = value }
			}
		} else {
			result.capture_name_map[entry.name.clone()] = result.highlights.len
			result.capture_names << entry.name.clone()
			result.highlights << entry.style
		}
	}
	result.capture_names.sort()
	return arc.new(result)
}

struct ThemeFile {
	themes []ThemeEntry @[required]
}
struct ThemeEntry {
	name string @[required]
	style ThemeStyle @[required]
}
struct ThemeStyle {
	syntax map[string]SyntaxStyleEntry @[required]
}
pub struct SyntaxStyleEntry {
pub:
	color ?string
	font_weight ?f32
	font_style ?string
}

pub fn (entry &SyntaxStyleEntry) to_highlight_style() HighlightStyle {
	color := if text := entry.color { ?Hsla(hex_to_hsla(&text)) } else { ?Hsla(none) }
	mut style := ?FontStyle(none)
	if text := entry.font_style {
		style = match text {
			'italic' { FontStyle.italic }
			'normal' { FontStyle.normal }
			'oblique' { FontStyle.oblique }
			else { none }
		}
	}
	return HighlightStyle{color:color,font_weight:entry.font_weight,font_style:style}
}

pub fn hex_to_hsla(text &string) Hsla {
	hex := text.trim_left('#')
	value := if hex.len in [6,8] { u32(strconv.parse_uint(hex,16,32) or { 0 }) } else { u32(0) }
	mut red := f32(0)
	mut green := f32(0)
	mut blue := f32(0)
	mut alpha := f32(1)
	if hex.len == 8 {
		red = f32((value >> 24) & 0xff)/255
		green = f32((value >> 16) & 0xff)/255
		blue = f32((value >> 8) & 0xff)/255
		alpha = f32(value & 0xff)/255
	} else {
		red = f32((value >> 16) & 0xff)/255
		green = f32((value >> 8) & 0xff)/255
		blue = f32(value & 0xff)/255
	}
	maximum := if red >= green && red >= blue { red } else if green >= blue { green } else { blue }
	minimum := if red <= green && red <= blue { red } else if green <= blue { green } else { blue }
	lightness := (maximum+minimum)/2
	delta := maximum-minimum
	if delta == 0 { return Hsla{l:lightness,a:alpha} }
	saturation := if lightness > 0.5 { delta/(2-maximum-minimum) } else { delta/(maximum+minimum) }
	mut hue := if maximum == red { (green-blue)/delta + if green < blue { f32(6) } else { f32(0) } } else if maximum == green { (blue-red)/delta+2 } else { (red-green)/delta+4 }
	hue /= 6
	return Hsla{h:hue,s:saturation,l:lightness,a:alpha}
}

pub fn load_theme(text &string, theme_name &string) arc.Arc[SyntaxTheme] {
	file := json2.decode[ThemeFile](text.clone(), strict: true) or { panic('failed to parse theme JSON') }
	for entry in file.themes {
		if entry.name != *theme_name { continue }
		mut names := entry.style.syntax.keys()
		names.sort()
		mut highlights := []NamedHighlight{cap:names.len}
		for name in names {
			style := entry.style.syntax[name]
			highlights << NamedHighlight{name:name.clone(),style:style.to_highlight_style()}
		}
		return arc.new(new_theme(highlights))
	}
	panic('theme "${*theme_name}" not found in theme JSON')
}

/// Load the "One Dark" syntax theme from the bundled theme JSON.
pub fn one_dark() arc.Arc[SyntaxTheme] {
	text := $embed_file('one.json').to_string()
	name := 'One Dark'
	return load_theme(&text,&name)
}
