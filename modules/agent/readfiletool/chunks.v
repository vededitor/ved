module readfiletool

import strings

fn number_chunks(chunks &[]string, start u32) string {
	mut output := strings.new_builder(128)
	write_lines_numbered(mut output, chunks, start)
	return output.str()
}
