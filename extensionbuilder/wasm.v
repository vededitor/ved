module extensionbuilder

const module_header = [u8(0),97,115,109,1,0,0,0]
const component_header = [u8(0),97,115,109,13,0,1,0]

fn append_leb(mut output []u8, value u32) {
	mut remaining:=value
	for {
		mut byte:=u8(remaining&0x7f)
		remaining>>=7
		if remaining!=0 { byte|=0x80 }
		output<<byte
		if remaining==0 { break }
	}
}
fn append_section(mut output []u8, id u8, data &[]u8) ! {
	if u64(data.len)>u64(0xffffffff) { return error('Wasm section exceeds u32 size') }
	output<<id
	append_leb(mut output,u32(data.len))
	output<<data.clone()
}

// This was adapted from:
// https://github.com/bytecodealliance/wasm-tools/blob/e8809bb17fcf69aa8c85cd5e6db7cff5cf36b1de/src/bin/wasm-tools/strip.rs
pub fn (builder &ExtensionBuilder) strip_custom_sections(input &[]u8) ![]u8 {
	payloads:=builder.host.get().parse_wasm(input)!
	return strip_payloads(input,&payloads)
}

pub fn keep_custom_section(name &string) bool {
	// Default strip everything but:
	// * the `name` section
	// * any `component-type` sections
	// * the `dylink.0` section
	// * our custom version section
	return *name=='name' || name.starts_with('component-type:') || *name=='dylink.0' || *name=='zed:api-version'
}

pub fn strip_payloads(input &[]u8, payloads &[]WasmPayload) ![]u8 {
	mut output:=[]u8{}
	mut stack:=[][]u8{}
	for payload in payloads {
		// Track nesting depth, so that we don't mess with inner producer sections:
		match payload.kind {
			.version_component { output<<component_header }
			.version_module { output<<module_header }
			.module_section,.component_section { stack<<output.clone();output=[]u8{};continue }
			.end {
				if stack.len==0 { break }
				mut parent:=stack.pop()
				is_component:=output.len>=component_header.len && output[..component_header.len]==component_header
				append_section(mut parent,if is_component {u8(4)} else {u8(1)},&output)!
				output=parent.clone()
			}
			else {}
		}
		if payload.kind==.custom_section && !keep_custom_section(&payload.custom_name) { continue }
		if payload.has_section {
			if payload.start<0 || payload.end<payload.start || payload.end>input.len { return error('invalid parser section range') }
			data:=input[payload.start..payload.end].clone()
			append_section(mut output,payload.section_id,&data)!
		}
	}
	return output
}
