// Public ownership integration control from modules/agent/copilotresponses/ownership_fixtures/positive.v.txt.
module check_copilotresponses
import modules.agent.copilotresponses
import sync.arc
pub fn run() {
 client := arc.new(copilotresponses.HttpClient{})
 request := copilotresponses.Request{model:'model'.to_owned()}
 assert !copilotresponses.is_vision_request(&request)
 assert !copilotresponses.is_vision_request(&request)
 mut missing := copilotresponses.MissingHost{}
 if _ := copilotresponses.stream_response(client.clone(),'token','url',request,false,copilotresponses.ChatLocation{},mut missing) { assert false }
 assert client.strong_count()==1
}
