module highlightstree

import math
import sync.arc

pub enum CategoryKind {
	text
	syntax
	semantic
}

pub struct HighlightCategory implements IClone {
pub:
	kind            CategoryKind
	key             string
	capture_name    string
	theme_key       ?string
	token_type      ?string
	token_modifiers ?string
}

pub fn (category &HighlightCategory) label() string {
	match category.kind {
		.text { return 'text: ${category.key}' }
		.syntax {
			if key := category.theme_key { return 'syntax: ${category.capture_name} → ${key}' }
			return 'syntax: ${category.capture_name}'
		}
		.semantic {
			mut label := 'semantic token'.to_owned()
			if kind := category.token_type { label += ': ${kind}' }
			if modifiers := category.token_modifiers { label += ' [${modifiers}]' }
			if key := category.theme_key { label += ' → ${key}' }
			return label
		}
	}
}

pub struct Point {
pub:
	row    int
	column int
}

fn compare_point(a Point, b Point) int {
	if a.row != b.row { return if a.row < b.row { -1 } else { 1 } }
	return if a.column == b.column {
		0
	} else if a.column < b.column {
		-1
	} else {
		1
	}
}

pub struct Anchor {
pub:
	buffer_id  u64
	excerpt_id u64
	point      Point
	offset     int
	valid      bool = true
}

pub struct AnchorRange {
pub:
	start Anchor
	end   Anchor
}

pub struct PointRange {
pub:
	start Point
	end   Point
}

pub struct Hsla {
pub:
	h f64
	s f64
	l f64
	a f64 = 1
}

pub struct HighlightStyle {
pub:
	color            ?Hsla
	background_color ?Hsla
	font_weight      ?int
	font_style       ?int
	strikethrough    ?bool
	underline        ?bool
}

pub struct HighlightEntry implements IClone {
pub:
	range              AnchorRange
	buffer_id          u64
	buffer_point_range PointRange
	range_display      string
	style              HighlightStyle
	category           HighlightCategory
}

// An item in the display list: either a separator between excerpts or a highlight entry.
pub struct DisplayItem implements IClone {
pub:
	separator bool
	label     string
	// Index into `cached_entries`.
	entry_ix int = -1
}

pub struct SyntaxCapture implements IClone {
pub:
	range        AnchorRange
	capture_name ?string
	highlight_id ?int
}

pub struct Excerpt implements IClone {
pub:
	id           u64
	buffer_id    u64
	path         ?string
	start_offset int
	end_offset   int
	captures     []SyntaxCapture
}

// Placeholder adapter for editor::MultiBufferSnapshot. Anchors and captures are supplied
// by the editor and tree-sitter modules; selection, filtering and sorting stay in this port.
pub struct Snapshot implements IClone {
pub:
	singleton bool = true
	excerpts  []Excerpt
}

fn (snapshot &Snapshot) contains(range AnchorRange) bool {
	if !range.start.valid || !range.end.valid { return false }
	for excerpt in snapshot.excerpts {
		if excerpt.id == range.start.excerpt_id && excerpt.id == range.end.excerpt_id {
			return true
		}
	}
	return false
}

pub struct ThemeEntry implements IClone {
pub:
	id    int
	name  string
	style HighlightStyle
}

pub struct SyntaxTheme implements IClone {
pub:
	entries []ThemeEntry
}

fn (theme &SyntaxTheme) style_named(name &string) bool {
	for entry in theme.entries { if entry.name == *name { return true } }
	return false
}

pub struct TextHighlight implements IClone {
pub:
	key    string
	style  HighlightStyle
	ranges []AnchorRange
}

pub struct SemanticRule implements IClone {
pub:
	modifiers []string
	styles    []string
}

pub struct SemanticToken implements IClone {
pub:
	range          AnchorRange
	style          HighlightStyle
	has_stylizer   bool = true
	token_type     ?string
	modifiers      []string
	modifier_label ?string
	rules          []SemanticRule
}

pub struct SemanticHighlightEntry implements IClone {
pub:
	range    AnchorRange
	style    HighlightStyle
	category HighlightCategory
}

pub struct Editor implements IClone {
pub:
	id              u64
	has_project     bool = true
	cursor          Anchor
	snapshot        Snapshot
	text_highlights []TextHighlight
	semantic_tokens []SemanticToken
}

pub struct Workspace {
pub:
	id u64
}

pub struct HighlightRefreshInput {
pub:
	snapshot            Snapshot
	text_highlights     []arc.Arc[TextHighlight]
	semantic_highlights []SemanticHighlightEntry
	syntax_theme        arc.Arc[SyntaxTheme]
}

// Placeholder operation adapter for external GPUI, workspace, and editor APIs. Each
// operation retains its payload so the host can execute the original side effect.
pub struct Operation implements IClone {
pub:
	kind      string
	entity_id u64
	key       u64
	ranges    []AnchorRange
	value     int
}

pub struct App {
pub mut:
	operations []Operation
}

fn (mut app App) notify(id u64) { app.operations << Operation{ kind: 'notify', entity_id: id } }

pub struct Node implements IClone {
pub:
	kind     string
	id       string
	text     string
	attrs    []string
	children []Node
	entry_ix int = -1
}

pub fn format_hsla_as_hex(color Hsla) string {
	chroma := (1 - math.abs(2 * color.l - 1)) * color.s
	h := ((color.h - math.floor(color.h)) * 6)
	x := chroma * (1 - math.abs(math.fmod(h, 2) - 1))
	m := color.l - chroma / 2
	mut r := 0.0
	mut g := 0.0
	mut b := 0.0
	if h < 1 {
		r = chroma
		g = x
	} else if h < 2 {
		r = x
		g = chroma
	} else if h < 3 {
		g = chroma
		b = x
	} else if h < 4 {
		g = x
		b = chroma
	} else if h < 5 {
		r = x
		b = chroma
	} else {
		r = chroma
		b = x
	}
	ri := u8(math.max(0, math.min(255, math.round((r + m) * 255))))
	gi := u8(math.max(0, math.min(255, math.round((g + m) * 255))))
	bi := u8(math.max(0, math.min(255, math.round((b + m) * 255))))
	ai := u8(math.max(0, math.min(255, math.round(color.a * 255))))
	if ai == 255 { return '#${ri:02X}${gi:02X}${bi:02X}' }
	return '#${ri:02X}${gi:02X}${bi:02X}${ai:02X}'
}

fn int_min(a int, b int) int { return if a < b { a } else { b } }

fn int_max(a int, b int) int { return if a > b { a } else { b } }
