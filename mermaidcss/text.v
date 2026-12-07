module mermaidcss

// Match Rust str::lines: lone CR is data; LF and CRLF terminate a line.
fn rust_lines(text &string) []string {
	if text.len == 0 { return []string{} }
	mut result := []string{}
	mut start := 0
	for i in 0 .. text.len {
		if (*text)[i] == `\n` {
			end := if i > start && (*text)[i - 1] == `\r` { i - 1 } else { i }
			result << (*text)[start..end]
			start = i + 1
		}
	}
	if start < text.len { result << (*text)[start..] }
	return result
}

fn rust_trim(text &string) string {
	return text.trim(' \t\n\v\f\r\u0085\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000')
}
