// SPDX-License-Identifier: Apache-2.0
module relpath

pub fn (mut buffer RelPathBuf) pop() bool {
	for index := buffer.data.len - 1; index >= 0; index-- {
		if buffer.data[index] == `/` {
			buffer.data = buffer.data[..index]
			return true
		}
	}
	if buffer.data.len != 0 {
		buffer.data = ''
		return true
	}
	return false
}

pub fn (mut buffer RelPathBuf) push['a](path &RelPath['a]) {
	if path.is_empty() { return }
	if buffer.data.len > 0 { buffer.data += '/' }
	buffer.data += path.text()
}

pub fn (mut buffer RelPathBuf) push_component(component &string) ! {
	if component.len == 0 || component.contains('/') || *component in ['.', '..'] {
		return error('invalid relative path component: ${*component}')
	}
	if buffer.data.len > 0 { buffer.data += '/' }
	buffer.data += *component
}

pub fn (mut buffer RelPathBuf) set_extension(extension &string) bool {
	if extension.contains('/') { panic('extension cannot contain path separators') }
	$if windows {
		if extension.contains('\\') { panic('extension cannot contain path separators') }
	}
	if buffer.data.len == 0 { return false }
	mut filename_start := 0
	for index := buffer.data.len - 1; index >= 0; index-- {
		if buffer.data[index] == `/` {
			filename_start = index + 1
			break
		}
	}
	mut stem_end := buffer.data.len
	for index := buffer.data.len - 1; index > filename_start; index-- {
		if buffer.data[index] == `.` {
			stem_end = index
			break
		}
	}
	new_value := if extension.len == 0 {
		buffer.data[..stem_end]
	} else {
		'${buffer.data[..stem_end]}.${*extension}'
	}
	buffer.data = new_value
	return true
}
