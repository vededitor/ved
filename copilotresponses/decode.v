module copilotresponses

import json2

struct Tag { kind string @[json:'type'; required] }
struct TextWire { text string @[required] }
struct RefusalWire { refusal string @[required] }
struct ImageWire { image_url ?string detail ResponseImageDetail }
struct ToolWire { name string @[required] description ?string parameters ?json2.Any strict ?bool }
struct InputMessageWire { role string @[required] content ?[]json2.Any status ?string }
struct InputCallWire { call_id string @[required] name string @[required] arguments string @[required] status ?ItemStatus thought_signature ?string }
struct CallOutputWire { call_id string @[required] output json2.Any @[required] status ?ItemStatus }
struct OutputMessageWire { id string @[required] role string @[required] content ?[]json2.Any }
struct OutputCallWire { id ?string call_id string @[required] name string @[required] arguments string @[required] status ?ItemStatus thought_signature ?string }
struct OutputReasoningWire { id string @[required] summary ?[]ResponseReasoningItem encrypted_content ?string }
struct ResponseWire { id ?string status ?string usage ?ResponseUsage output []json2.Any @[required] incomplete_details ?IncompleteDetails error ?ResponseError }
struct ErrorEventWire { error ResponseError @[required] }
struct ResponseEventWire { response json2.Any @[required] }
struct ItemEventWire { output_index u64 @[required] sequence_number ?u64 item json2.Any @[required] }
struct DeltaEventWire { item_id string @[required] output_index u64 @[required] delta string @[required] }

pub fn decode_tool(text string) !ToolDefinition {
	tag := json2.decode[Tag](text,strict:true)!
	if tag.kind != 'function' { return error('unknown tool definition: ${tag.kind}') }
	wire := json2.decode[ToolWire](text,strict:true)!
	return ToolDefinition{name:wire.name.clone(),description:if value:=wire.description{value.clone()}else{none},parameters:if value:=wire.parameters{clone_json(&value)}else{none},strict:wire.strict}
}
pub fn decode_tool_choice(text string) !ToolChoice {
	value := json2.decode[json2.Any](text,strict:true)!
	if value is string {
		return match value {
			'auto' { ToolChoice{kind:.auto} }
			'required' { ToolChoice{kind:.required} }
			'none' { ToolChoice{kind:.none} }
			else { return error('unknown tool choice: ${value}') }
		}
	}
	return ToolChoice{kind:.other,definition:decode_tool(text)!}
}

pub fn decode_input_content(text string) !ResponseInputContent {
	tag := json2.decode[Tag](text,strict:true)!
	if tag.kind == 'input_text' || tag.kind == 'output_text' {
		wire := json2.decode[TextWire](text,strict:true)!
		return ResponseInputContent{kind:if tag.kind=='input_text'{.input_text}else{.output_text},text:wire.text.clone()}
	}
	if tag.kind == 'input_image' {
		wire := json2.decode[ImageWire](text,strict:true)!
		return ResponseInputContent{kind:.input_image,image_url:if value:=wire.image_url{value.clone()}else{none},detail:wire.detail}
	}
	return error('unknown input content type: ${tag.kind}')
}

fn decode_input_contents(values &[]json2.Any) ![]ResponseInputContent {
	mut result := []ResponseInputContent{}
	for value in values { result << decode_input_content(json2.encode(value))! }
	return result
}

pub fn decode_function_output(value &json2.Any) !ResponseFunctionOutput {
	if value is string { return ResponseFunctionOutput{text:value.clone()} }
	if value is []json2.Any { return ResponseFunctionOutput{kind:.content,content:decode_input_contents(value)!} }
	return error('function output must be a string or input-content array')
}

pub fn decode_input_item(text string) !ResponseInputItem {
	tag := json2.decode[Tag](text,strict:true)!
	match tag.kind {
		'message' {
			wire := json2.decode[InputMessageWire](text,strict:true)!
			return ResponseInputItem{kind:.message,role:wire.role.clone(),content:if values:=wire.content{decode_input_contents(&values)!}else{none},message_status:if value:=wire.status{value.clone()}else{none}}
		}
		'function_call' {
			wire := json2.decode[InputCallWire](text,strict:true)!
			return ResponseInputItem{kind:.function_call,call_id:wire.call_id.clone(),name:wire.name.clone(),arguments:wire.arguments.clone(),status:wire.status,thought_signature:if value:=wire.thought_signature{value.clone()}else{none}}
		}
		'function_call_output' {
			wire := json2.decode[CallOutputWire](text,strict:true)!
			return ResponseInputItem{kind:.function_call_output,call_id:wire.call_id.clone(),output:decode_function_output(&wire.output)!,status:wire.status}
		}
		'reasoning' {
			wire := json2.decode[ResponseReasoningInputItem](text,strict:true)!
			return ResponseInputItem{kind:.reasoning,id:if value:=wire.id{value.clone()}else{none},summary:wire.summary.clone(),encrypted_content:if value:=wire.encrypted_content{value.clone()}else{none}}
		}
		else { return error('unknown response input type: ${tag.kind}') }
	}
}

pub fn decode_output_content(text string) !ResponseOutputContent {
	tag := json2.decode[Tag](text,strict:true)!
	match tag.kind {
		'output_text' { wire:=json2.decode[TextWire](text,strict:true)!; return ResponseOutputContent{kind:.output_text,text:wire.text.clone()} }
		'refusal' { wire:=json2.decode[RefusalWire](text,strict:true)!; return ResponseOutputContent{kind:.refusal,refusal:wire.refusal.clone()} }
		else { return error('unknown output content type: ${tag.kind}') }
	}
}

fn decode_output_contents(values &[]json2.Any) ![]ResponseOutputContent {
	mut result := []ResponseOutputContent{}
	for value in values { result << decode_output_content(json2.encode(value))! }
	return result
}

pub fn decode_output_item(text string) !ResponseOutputItem {
	tag := json2.decode[Tag](text,strict:true)!
	match tag.kind {
		'message' {
			wire:=json2.decode[OutputMessageWire](text,strict:true)!
			return ResponseOutputItem{kind:.message,id:wire.id.clone(),role:wire.role.clone(),content:if values:=wire.content{decode_output_contents(&values)!}else{none}}
		}
		'function_call' {
			wire:=json2.decode[OutputCallWire](text,strict:true)!
			return ResponseOutputItem{kind:.function_call,id:if value:=wire.id{value.clone()}else{none},call_id:wire.call_id.clone(),name:wire.name.clone(),arguments:wire.arguments.clone(),status:wire.status,thought_signature:if value:=wire.thought_signature{value.clone()}else{none}}
		}
		'reasoning' {
			wire:=json2.decode[OutputReasoningWire](text,strict:true)!
			return ResponseOutputItem{kind:.reasoning,id:wire.id.clone(),summary:if value:=wire.summary{value.clone()}else{none},encrypted_content:if value:=wire.encrypted_content{value.clone()}else{none}}
		}
		else { return error('unknown response output type: ${tag.kind}') }
	}
}

pub fn decode_response(text string) !Response {
	wire := json2.decode[ResponseWire](text,strict:true)!
	mut output := []ResponseOutputItem{}
	for item in wire.output { output << decode_output_item(json2.encode(item))! }
	return Response{id:if value:=wire.id{value.clone()}else{none},status:if value:=wire.status{value.clone()}else{none},usage:wire.usage,output:output,incomplete_details:wire.incomplete_details,error:if value:=wire.error{value.clone()}else{none}}
}

pub fn decode_event(text string) !StreamEvent {
	tag := json2.decode[Tag](text,strict:true)!
	match tag.kind {
		'error' {
			wire:=json2.decode[ErrorEventWire](text,strict:true)!
			return StreamEvent{kind:.generic_error,error:wire.error.clone()}
		}
		'response.created','response.incomplete','response.completed','response.failed' {
			wire:=json2.decode[ResponseEventWire](text,strict:true)!
			kind:=match tag.kind{'response.created'{EventKind.created}'response.incomplete'{.incomplete}'response.completed'{.completed}else{.failed}}
			return StreamEvent{kind:kind,response:decode_response(json2.encode(wire.response))!}
		}
		'response.output_item.added','response.output_item.done' {
			wire:=json2.decode[ItemEventWire](text,strict:true)!
			return StreamEvent{kind:if tag.kind=='response.output_item.added'{.output_item_added}else{.output_item_done},output_index:wire.output_index,sequence_number:wire.sequence_number,item:decode_output_item(json2.encode(wire.item))!}
		}
		'response.output_text.delta' {
			wire:=json2.decode[DeltaEventWire](text,strict:true)!
			return StreamEvent{kind:.output_text_delta,item_id:wire.item_id.clone(),output_index:wire.output_index,delta:wire.delta.clone()}
		}
		else { return StreamEvent{kind:.unknown} }
	}
}
