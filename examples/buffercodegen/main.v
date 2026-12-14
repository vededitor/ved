module main

import modules.agent.buffercodegen

fn main() {
	mut filter := buffercodegen.new_strip_invalid_spans()
	filter.push('```v\nprintln(')
	filter.push("'hello')<|CURSOR|>\n```")
	filter.finish()
	mut completion := ''
	for {
		item := filter.poll_next()
		if item.kind == .done { break }
		assert item.kind == .item
		completion += item.text
	}
	assert completion == "println('hello')"
	println(completion)
}
