module acppatch

// Functional adapter translated from diffy 0.4.2 src/patch/parse.rs, the exact
// Cargo.lock dependency. It preserves preamble skipping, filename escaping,
// no-newline markers, hunk counts and ordering. See diffy_data/ for provenance.
struct HunkRange implements Copy { start u32; count u32 }
enum LineKind { context delete insert }
struct ParsedLine implements IClone { kind LineKind; text string }
struct ParsedHunk { old_range HunkRange; new_range HunkRange; lines []ParsedLine }
struct ParsedPatch { original ?string; modified ?string; hunks []ParsedHunk }
struct PatchParser { lines []string; mut: cursor int }
fn diffy_error(message string) IError { return error('error parsing patch: ' + message) }

fn parse_diffy(input &string) !ParsedPatch {
	mut parser := PatchParser{lines:inclusive_lines(input)}
	for parser.cursor < parser.lines.len {
		line := &parser.lines[parser.cursor]
		if line.starts_with('--- ') || line.starts_with('+++ ') || line.starts_with('@@ ') { break }
		parser.cursor++
	}
	mut original := ?string(none)
	mut modified := ?string(none)
	for parser.cursor < parser.lines.len {
		line := &parser.lines[parser.cursor]
		if line.starts_with('--- ') {
			if original != none { return diffy_error("multiple '---' lines") }
			original = parse_filename(line)!
		} else if line.starts_with('+++ ') {
			if modified != none { return diffy_error("multiple '+++' lines") }
			modified = parse_filename(line)!
		} else { break }
		parser.cursor++
	}
	mut hunks := []ParsedHunk{}
	for parser.cursor < parser.lines.len { hunks << parse_hunk(mut parser)! }
	for index in 1 .. hunks.len {
		if u64(hunks[index - 1].old_range.start) + hunks[index - 1].old_range.count > hunks[index].old_range.start || u64(hunks[index - 1].new_range.start) + hunks[index - 1].new_range.count > hunks[index].new_range.start { return diffy_error('Hunks not in order or overlap') }
	}
	return ParsedPatch{original:original,modified:modified,hunks:hunks}
}
fn needs_filename_escape(byte u8) bool { return byte in [u8(`\n`),`\t`,0,`\r`,`"`,`\\`] }
fn parse_filename(line &string) !string {
	value := (*line)[4..]
	end := if tab := value.index('\t') { tab } else if newline := value.index('\n') { newline } else { return diffy_error('filename unterminated') }
	filename := value[..end]
	if filename.len >= 2 && filename.starts_with('"') && filename.ends_with('"') {
		return decode_quoted_filename(&filename)
	}
	for byte in filename { if needs_filename_escape(byte) { return diffy_error('invalid char in unquoted filename') } }
	return filename.clone()
}
fn parse_hunk(mut parser PatchParser) !ParsedHunk {
	header := &parser.lines[parser.cursor]
	parser.cursor++
	if !header.starts_with('@@ ') { return diffy_error('unable to parse hunk header') }
	input := (*header)[3..]
	end := input.index(' @@') or { return diffy_error('hunk header unterminated') }
	ranges := input[..end]
	space := ranges.index(' ') or { return diffy_error('unable to parse hunk header') }
	old := ranges[..space]
	new := ranges[space + 1..]
	if !old.starts_with('-') || !new.starts_with('+') { return diffy_error('unable to parse hunk header') }
	old_text := old[1..]
	new_text := new[1..]
	old_range := parse_range(&old_text)!
	new_range := parse_range(&new_text)!
	lines := parse_hunk_lines(mut parser)!
	mut old_count := u64(0)
	mut new_count := u64(0)
	for index in 0 .. lines.len {
		if lines[index].kind != .insert { old_count++ }
		if lines[index].kind != .delete { new_count++ }
	}
	if old_count != old_range.count || new_count != new_range.count { return diffy_error('Hunk header does not match hunk') }
	return ParsedHunk{old_range:old_range,new_range:new_range,lines:lines}
}
fn parse_range(text &string) !HunkRange {
	comma := text.index(',') or { text.len }
	start_text := (*text)[..comma]
	count_text := if comma == text.len { '1' } else { (*text)[comma + 1..] }
	start := decimal_u32(&start_text) or { return diffy_error("can't parse range") }
	count := decimal_u32(&count_text) or { return diffy_error("can't parse range") }
	return HunkRange{start:start,count:count}
}
fn parse_hunk_lines(mut parser PatchParser) ![]ParsedLine {
	mut lines := []ParsedLine{}
	mut no_newline_context := false
	mut no_newline_delete := false
	mut no_newline_insert := false
	for parser.cursor < parser.lines.len {
		line := &parser.lines[parser.cursor]
		if line.starts_with('@') { break }
		if no_newline_context { return diffy_error('expected end of hunk') }
		if line.starts_with(' ') { lines << ParsedLine{kind:.context,text:(*line)[1..].clone()} }
		else if line.starts_with('\n') { lines << ParsedLine{kind:.context,text:line.clone()} }
		else if line.starts_with('-') {
			if no_newline_delete { return diffy_error('expected no more deleted lines') }
			lines << ParsedLine{kind:.delete,text:(*line)[1..].clone()}
		} else if line.starts_with('+') {
			if no_newline_insert { return diffy_error('expected no more inserted lines') }
			lines << ParsedLine{kind:.insert,text:(*line)[1..].clone()}
		} else if line.starts_with('\\ No newline at end of file') {
			if lines.len == 0 { return diffy_error("unexpected 'No newline at end of file' line") }
			last := lines.pop()
			match last.kind { .context {no_newline_context=true} .delete {no_newline_delete=true} .insert {no_newline_insert=true} }
			if !last.text.ends_with('\n') { return diffy_error('missing newline') }
			lines << ParsedLine{kind:last.kind,text:last.text[..last.text.len - 1].clone()}
		} else { return diffy_error('unexpected line in hunk body') }
		parser.cursor++
	}
	return lines
}

fn decode_diffy_escaped(escaped &string) !string {
	mut output := []u8{}
	mut offset := 0
	for offset < escaped.len {
		byte := (*escaped)[offset]
		offset++
		if byte == `\\` {
			if offset == escaped.len { return diffy_error('expected escaped character') }
			decoded := match (*escaped)[offset] {
				`n` { u8(`\n`) } `t` { u8(`\t`) } `0` { u8(0) }
				`r` { u8(`\r`) } `"` { u8(`"`) } `\\` { u8(`\\`) }
				else { return diffy_error('invalid escaped character') }
			}
			offset++
			output << decoded
		} else if needs_filename_escape(byte) { return diffy_error('invalid unescaped character') }
		else { output << byte }
	}
	return output.bytestr()
}

// Keep the owned slice in one lexical scope; the decoder itself borrows it.
fn decode_quoted_filename(filename &string) !string {
	escaped := (*filename)[1..filename.len - 1]
	return decode_diffy_escaped(&escaped)
}
