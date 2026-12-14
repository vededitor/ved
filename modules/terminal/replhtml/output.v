// Zed crates/repl/src/outputs/html.rs.
module replhtml
import modules.ui.htmlmarkdownwriter
// The HTML5 parser provides the DOM root; V UI REPL renders the resulting markdown.
pub interface HtmlParser {
	parse(html &string) !u64
}
// Convert HTML to Markdown for rendering in the REPL.
pub fn html_to_markdown(html &string,parser &HtmlParser,dom &htmlmarkdownwriter.Dom) !string {
	// WebpageChromeRemover must come first to skip style, script, head, nav tags
	mut handlers:=[]htmlmarkdownwriter.HandleTag{}
	handlers << htmlmarkdownwriter.WebpageChromeRemover{}
	handlers << htmlmarkdownwriter.ParagraphHandler{}
	handlers << htmlmarkdownwriter.HeadingHandler{}
	handlers << htmlmarkdownwriter.ListHandler{}
	handlers << htmlmarkdownwriter.new_table_handler()
	handlers << htmlmarkdownwriter.StyledTextHandler{}
	handlers << htmlmarkdownwriter.CodeHandler{}
	root:=parser.parse(html)!
	mut writer:=htmlmarkdownwriter.new()
	markdown:=writer.run(root,dom,mut handlers)!
	return clean_markdown_tables(&markdown)
}
// Clean up markdown table formatting and ensure tables have separator rows.
pub fn clean_markdown_tables(markdown &string) string {
	lines:=markdown.split_into_lines()
	mut result:=[]string{}
	mut in_table:=false
	mut has_separator:=false
	for i in 0 .. lines.len {
		trimmed:=lines[i].trim_space()
		if trimmed.starts_with('|') {
			normalized:=normalize_table_row(&trimmed)
			if !in_table {
				// Starting a new table
				in_table=true;has_separator=false
			}
			// Check if this line is a separator row
			if trimmed.contains('---') {has_separator=true}
			result << normalized.clone()
			// If this is the first row and no separator exists yet,
			// check if next row is a table row (not separator) and add one
			if !has_separator && i+1<lines.len && lines[i+1].trim_space().starts_with('|') && !lines[i+1].contains('---') {
				// Insert separator after first row
				cols:=normalized.count('|')-1
				if cols>0 {result << '| '+[]string{len:cols,init:'---'}.join(' | ')+' |';has_separator=true}
			}
		} else {
			// Not a table row
			if trimmed!='' {result << trimmed}
			in_table=false;has_separator=false
		}
	}
	return result.join('\n')
}
// Normalize a table row by trimming cells and ensuring consistent spacing.
pub fn normalize_table_row(row &string) string {
	parts:=row.split('|')
	mut cells:=[]string{}
	for i in 0 .. parts.len {cells << parts[i].trim_space()}
	return cells.join(' | ').trim_space()
}
