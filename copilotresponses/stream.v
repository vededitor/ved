module copilotresponses

import sync.arc

pub struct StreamItem implements IClone { pub: event StreamEvent error string failed bool }
pub struct EventStream {
mut:
	bodies []arc.Arc[Body]
	events []StreamItem
	index int
	ended bool
}

pub fn stream_response(client arc.Arc[HttpClient],oauth_token string,api_url string,request Request,
	is_user_initiated bool,location ChatLocation,mut host Host) !EventStream {
	mut headers:=host.request_headers(&oauth_token,is_user_initiated,&location)!
	if is_vision_request(&request) { headers['Copilot-Vision-Request']='true' }
	response:=host.send(client.get(),HttpRequest{method:'POST',url:api_url,headers:headers,body:request.json()})!
	if response.status<200 || response.status>=300 {
		body:=host.read_body(response.body.clone())!
		return error('Failed to connect to API: ${response.status_display} ${body}')
	}
	if request.stream { return EventStream{bodies:[response.body.clone()]} }
	// Simulate streaming this makes the mapping of this function return more straight-forward to handle if all callers assume it streams.
	// Removes the need of having a method to map StreamEvent and another to map Response to a LanguageCompletionEvent
	body:=host.read_body(response.body.clone())!
	parsed:=decode_response(body.clone()) or {
		host.log_error('Failed to parse Copilot non-streaming response: `${err.msg()}`\nResponse: `${body}`')
		return err
	}
	return EventStream{events:simulate_stream(parsed)}
}

pub fn simulate_stream(response Response) []StreamItem {
	mut events:=[StreamItem{event:StreamEvent{kind:.created,response:response.clone()}}]
	for index,item in response.output {
		events<<StreamItem{event:StreamEvent{kind:.output_item_added,output_index:u64(index),item:item.clone()}}
		if item.kind==.message {
			if content:=item.content {
				for part in content {
					if part.kind==.output_text { events<<StreamItem{event:StreamEvent{kind:.output_text_delta,item_id:item.id or { '' },output_index:u64(index),delta:part.text.clone()}} }
				}
			}
		}
		events<<StreamItem{event:StreamEvent{kind:.output_item_done,output_index:u64(index),item:item.clone()}}
	}
	kind:=if response.error!=none{EventKind.failed}else if response.incomplete_details!=none{EventKind.incomplete}else{EventKind.completed}
	events<<StreamItem{event:StreamEvent{kind:kind,response:response.clone()}}
	return events
}

pub fn (mut stream EventStream) next(mut host Host) ?StreamItem {
	if stream.ended { return none }
	if stream.bodies.len==0 {
		if stream.index>=stream.events.len { stream.ended=true; return none }
		result:=stream.events[stream.index].clone()
		stream.index++
		return result
	}
	for {
		line:=host.next_line(stream.bodies[0].get()) or { return StreamItem{failed:true,error:err.msg()} }
		if line.eof { stream.ended=true; stream.bodies=[]arc.Arc[Body]{}; return none }
		if !line.text.starts_with('data: ') { continue }
		text:=line.text[6..]
		if text.starts_with('[DONE]') || text=='' { continue }
		event:=decode_event(text.clone()) or {
			host.log_error('Failed to parse Copilot responses stream event: `${err.msg()}`\nResponse: `${text}`')
			return StreamItem{failed:true,error:err.msg()}
		}
		return StreamItem{event:event}
	}
	return none
}
