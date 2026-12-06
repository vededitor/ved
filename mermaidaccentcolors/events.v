module mermaidaccentcolors

import encoding.utf8

// Typed quick-xml event boundary. Attribute values retain their raw XML spelling;
// the source's normalized_value operation is implemented below. A parser may
// attach its precise failure at the offending attribute or iterator item.
pub struct Attribute implements IClone {
pub:
	key         string
	value       string
	parse_error string
}

pub struct Element implements IClone {
pub:
	name       string
	attributes []Attribute
}

pub enum EventKind {
	start
	empty
	end
	text
	comment
	declaration
	eof
}

pub struct Event implements IClone {
pub:
	kind    EventKind
	element Element
	text    string
}

pub struct EventItem {
pub:
	event      Event
	error_text ?string
}

pub interface EventSource {
mut:
	next() ?EventItem
}

struct ArraySource {
mut:
	items []Event
}

// Own all queued events and transfer each next event out of the queue.
pub fn array_source(events []Event) EventSource {
	mut source := ArraySource{ items: events }
	source.items.reverse_in_place()
	return source
}

fn (mut source ArraySource) next() ?EventItem {
	if source.items.len == 0 { return none }
	return EventItem{ event: source.items.pop() }
}

struct AttributeValue {
	present bool
	raw     string
}

fn (element &Element) attribute(name string) !AttributeValue {
	mut seen := map[string]bool{}
	for index in 0 .. element.attributes.len {
		attr := &element.attributes[index]
		if attr.parse_error != '' { return error(attr.parse_error) }
		if attr.key in seen { return error('duplicate XML attribute: ${attr.key}') }
		seen[attr.key] = true
		if attr.key == name { return AttributeValue{ present: true, raw: attr.value.clone() } }
	}
	return AttributeValue{}
}

// XML 1.0 attribute normalization: literal whitespace becomes a space while
// numeric references retain the referenced character. Returned strings own data.
pub fn normalize_attribute(raw &string) !string {
	if !utf8.validate_str(*raw) { return error('invalid UTF-8 XML attribute') }
	for value in raw.runes() {
		if !valid_xml_character(u32(value)) { return error('invalid XML character') }
	}
	mut bytes := []u8{cap: raw.len}
	mut index := 0
	for index < raw.len {
		byte := (*raw)[index]
		if byte == `&` {
			mut last := index + 1
			for last < raw.len && (*raw)[last] != `;` { last++ }
			if last >= raw.len { return error('unterminated XML entity') }
			entity := (*raw)[index + 1..last]
			mut codepoint := u32(0)
			match entity {
				'amp' { codepoint = `&` }
				'lt' { codepoint = `<` }
				'gt' { codepoint = `>` }
				'quot' { codepoint = `"` }
				'apos' { codepoint = `'` }
				else {
					if entity.starts_with('#x') {
						codepoint = parse_xml_number(entity[2..], 16)!
					} else if entity.starts_with('#') {
						codepoint = parse_xml_number(entity[1..], 10)!
					} else {
						return error('unknown XML entity: ${entity}')
					}
					if !valid_xml_character(codepoint) {
						return error('invalid XML character reference')
					}
				}
			}
			bytes << rune(codepoint).str().bytes()
			index = last + 1
			continue
		}
		if byte == 0 { return error('invalid XML character') }
		if byte == `\r` {
			bytes << u8(` `)
			if index + 1 < raw.len && (*raw)[index + 1] == `\n` { index++ }
		} else if byte == `\n` || byte == `\t` {
			bytes << u8(` `)
		} else {
			bytes << byte
		}
		index++
	}
	return bytes.bytestr()
}

fn valid_xml_character(value u32) bool {
	return value == 9 || value == 10 || value == 13 || (value >= 0x20 && value <= 0xd7ff) || (value >= 0xe000 && value <= 0xfffd) || (value >= 0x10000 && value <= 0x10ffff)
}

fn escape_attribute(value &string) string {
	return value.replace('&', '&amp;').replace('"', '&quot;').replace('<', '&lt;').replace('>', '&gt;').replace("'", '&apos;')
}

/// Adds a CSS class to an element, preserving any existing classes.
pub fn add_class(element &Element, class_to_add &string) !Element {
	if !utf8.validate_str(element.name) { return error('invalid UTF-8 XML element name') }
	mut attributes := []Attribute{cap: element.attributes.len + 1}
	mut seen := map[string]bool{}
	mut found := false
	for index in 0 .. element.attributes.len {
		attr := &element.attributes[index]
		if attr.parse_error != '' { return error(attr.parse_error) }
		if attr.key in seen { return error('duplicate XML attribute: ${attr.key}') }
		seen[attr.key] = true
		if attr.key.all_after_last(':') == 'class' {
			existing := normalize_attribute(&attr.value)!
			new_class := '${existing} ${*class_to_add}'
			attributes << Attribute{ key: 'class', value: escape_attribute(&new_class) }
			found = true
		} else {
			attributes << attr.clone()
		}
	}
	if !found { attributes << Attribute{ key: 'class', value: escape_attribute(class_to_add) } }
	return Element{ name: element.name.clone(), attributes: attributes }
}

/// Wraps [`add_class`] and preserves the `Start`/`Empty` variant of the original event.
pub fn add_to_event(event &Event, element &Element, class &string) !Event {
	new_element := add_class(element, class)!
	return Event{ kind: if event.kind == .start { .start } else { .empty }, element: new_element }
}

fn unicode_fields(text &string) []string {
	mut fields := []string{}
	mut current := []rune{}
	for value in text.runes() {
		if utf8.is_space(value) {
			if current.len > 0 {
				fields << current.clone().string()
				current.clear()
			}
		} else {
			current << value
		}
	}
	if current.len > 0 { fields << current.clone().string() }
	return fields
}

fn parse_xml_number(text string, base u32) !u32 {
	if text.len == 0 { return error('empty XML character reference') }
	mut number := u32(0)
	for byte in text {
		digit := if byte >= `0` && byte <= `9` {
			u32(byte - `0`)
		} else if base == 16 && byte >= `a` && byte <= `f` {
			u32(byte - `a` + 10)
		} else if base == 16 && byte >= `A` && byte <= `F` {
			u32(byte - `A` + 10)
		} else {
			return error('invalid XML character reference digit')
		}
		if digit >= base || number > (u32(0x10ffff) - digit) / base {
			return error('XML character reference out of range')
		}
		number = number * base + digit
	}
	return number
}
