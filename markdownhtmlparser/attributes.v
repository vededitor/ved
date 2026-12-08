module markdownhtmlparser

import strconv

pub fn attr_value(attrs &[]HtmlAttribute, name string) ?string {
	for attr in attrs { if attr.name == name { return attr.value.clone() } }
	return none
}

pub fn extract_styles_from_attributes(attrs &[]HtmlAttribute) map[string]string {
	mut styles := map[string]string{}
	if style := attr_value(attrs, 'style') {
		for declaration in style.split(';') {
			if separator := declaration.index(':') {
				styles[declaration[..separator].trim_space().to_lower()] = declaration[separator + 1..].trim_space().clone()
			}
		}
	}
	return styles
}

pub fn html_style_from_html_styles(styles map[string]string) ?HtmlHighlightStyle {
	mut style := HtmlHighlightStyle{}
	match styles['text-decoration'].to_lower() {
		'underline' { style.underline = true }
		'line-through' { style.strikethrough = true }
		else {}
	}
	match styles['font-style'].to_lower() {
		'italic' { style.italic = true }
		'oblique' { style.oblique = true }
		else {}
	}
	if value := styles['font-weight'] {
		match value.to_lower() {
			'bold' { style.weight = 700 }
			'lighter' { style.weight = 100 }
			else {
				if weight := parse_float(&value) { style.weight = weight }
			}
		}
	}
	if style == HtmlHighlightStyle{} { return none }
	return style
}

pub fn parse_text_align(value &string) ?TextAlign {
	return match value.trim_space().to_lower() {
		'left' { TextAlign.left }
		'center' { TextAlign.center }
		'right' { TextAlign.right }
		else { none }
	}
}

pub fn text_align_from_styles(styles &map[string]string) ?TextAlign {
	value := styles['text-align'] or { return none }
	return parse_text_align(&value)
}

pub fn text_align_from_attributes(attrs &[]HtmlAttribute, styles &map[string]string) ?TextAlign {
	if alignment := text_align_from_styles(styles) { return alignment }
	value := attr_value(attrs, 'align')?
	return parse_text_align(&value)
}

pub fn extract_image(source_range SourceRange, attrs &[]HtmlAttribute) ?HtmlImage {
	src := attr_value(attrs, 'src')?
	mut image := new_image(src, source_range)
	if alt := attr_value(attrs, 'alt') { image.set_alt_text(alt) }
	styles := extract_styles_from_attributes(attrs)
	if value := image_dimension(attrs, &styles, 'width') { image.set_width(value) }
	if value := image_dimension(attrs, &styles, 'height') { image.set_height(value) }
	return image
}

fn image_dimension(attrs &[]HtmlAttribute, styles &map[string]string, name string) ?DefiniteLength {
	if value := attr_value(attrs, name) { return parse_html_element_dimension(&value) }
	if value := styles[name] { return parse_html_element_dimension(&value) }
	return none
}

fn parse_float(value &string) ?f32 {
	if value.len == 0 || value.trim_space() != *value { return none }
	return f32(strconv.atof64(*value) or { return none })
}

pub fn parse_html_element_dimension(value &string) ?DefiniteLength {
	mut text := value.clone()
	if text.ends_with('%') {
		for text.ends_with('%') { text = text[..text.len - 1] }
		return DefiniteLength{ kind: .relative, value: parse_float(&text)? / 100 }
	}
	for text.ends_with('px') { text = text[..text.len - 2] }
	return DefiniteLength{ kind: .pixels, value: parse_float(&text)? }
}

fn span_attribute(attrs &[]HtmlAttribute, name string) u64 {
	value := attr_value(attrs, name) or { return 1 }
	if value.len == 0 || value.trim_space() != value || value.starts_with('-') { return 1 }
	parsed := strconv.parse_uint(value, 10, 64) or { return 1 }
	return if parsed > 0 { parsed } else { u64(1) }
}
