module skilltool

pub fn xml_escape(input &string) string {
	mut out := []u8{cap: input.len}
	for ch in input.bytes() {
		match ch {
			`&` { out << '&amp;'.bytes() }
			`<` { out << '&lt;'.bytes() }
			`>` { out << '&gt;'.bytes() }
			`"` { out << '&quot;'.bytes() }
			`'` { out << '&apos;'.bytes() }
			else { out << ch }
		}
	}
	return out.bytestr()
}

pub fn neutralize_envelope_tags(input &string) string {
	return input.replace('<skill_content', '&lt;skill_content').replace('</skill_content', '&lt;/skill_content')
}

fn rust_whitespace(ch rune) bool {
	return (ch >= 9 && ch <= 13) || ch == 32 || ch == 0x85 || ch == 0xa0 || ch == 0x1680 ||
		(ch >= 0x2000 && ch <= 0x200a) || ch == 0x2028 || ch == 0x2029 || ch == 0x202f || ch == 0x205f || ch == 0x3000
}

fn trim_body(body &string) string {
	chars := body.runes()
	mut first := 0
	mut last := chars.len
	for first < last && rust_whitespace(chars[first]) { first++ }
	for last > first && rust_whitespace(chars[last - 1]) { last-- }
	return chars[first..last].string()
}

pub fn render_skill_envelope(skill &Skill, body &string) string {
	source := match skill.source { .built_in { 'built-in' } .global { 'global' } .project_local { 'project-local' } }
	mut out := '<skill_content name="${xml_escape(&skill.name)}">\n<source>${xml_escape(&source)}</source>\n'
	if skill.source == .project_local { out += '<worktree>${xml_escape(&skill.worktree_root_name)}</worktree>\n' }
	out += '<directory>${xml_escape(&skill.directory_path.display)}</directory>\n'
	out += 'Relative paths in this skill resolve against <directory>.\n\n'
	trimmed := trim_body(body)
	out += neutralize_envelope_tags(&trimmed)
	out += '\n</skill_content>\n'
	return out
}
