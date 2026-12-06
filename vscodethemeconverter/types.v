module vscodethemeconverter

// Local typed adapters for the unported VS Code/theme importer data model.
// `colors` keys retain the Rust nested field spelling (for example
// `editor_gutter.added_background`); absent keys are None, including empty strings.
pub enum Appearance {
	light
	dark
}

pub enum FontStyleContent {
	italic
	oblique
}

pub struct TokenScope implements IClone {
pub:
	many   bool
	values []string
}

pub struct TokenSettings implements IClone {
pub:
	foreground ?string
	background ?string
	font_style ?string
}

pub struct TokenColor implements IClone {
pub:
	name     ?string
	scope    ?TokenScope
	settings TokenSettings
}

pub struct VsCodeTheme implements IClone {
pub:
	colors       map[string]string
	token_colors []TokenColor
}

pub struct ThemeMetadata implements IClone {
pub:
	name       string
	appearance Appearance
}

pub struct HighlightStyleContent implements IClone {
pub:
	color            ?string
	background_color ?string
	font_style       ?FontStyleContent
	font_weight      ?int
}

pub fn (style &HighlightStyleContent) is_empty() bool {
	return style.color == none && style.background_color == none && style.font_style == none && style.font_weight == none
}

// Ordered entries are the adapter for IndexMap, retaining enum insertion order.
pub struct SyntaxStyle implements IClone {
pub:
	name  string
	style HighlightStyleContent
}

pub struct ThemeStyleContent {
pub:
	window_background_appearance string = 'opaque'
	accents                      []string
	colors                       ThemeColorsContent
	status                       StatusColorsContent
	players                      []string
	syntax                       []SyntaxStyle
}

pub struct ThemeContent {
pub:
	name       string
	appearance Appearance
	style      ThemeStyleContent
}
