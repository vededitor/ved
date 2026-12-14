// SPDX-License-Identifier: GPL-3.0-or-later
module websearchtool

import json

pub const name='search_web'
pub struct WebSearchToolInput {pub: query string}
pub struct SearchResult implements IClone {pub: title string; url string; text string}
pub struct WebSearchResponse implements IClone {pub: results []SearchResult}
pub struct Failure {pub: error string}
pub type WebSearchToolOutput = WebSearchResponse | Failure
pub struct ResourceLink {pub: title string; uri string; description string}
pub interface ToolInput {
 receive() !WebSearchToolInput
}
pub enum SearchStatus {success failed cancelled}
pub struct SearchCompletion {pub: status SearchStatus; response WebSearchResponse; message string}
pub interface Host {
mut:
 // Permission must be granted before querying. The host races the
 // provider's search with user cancellation and drops the losing task.
 authorize(string,string,[]string) !
 has_active_provider() bool
 search_until_cancelled(string) SearchCompletion
 update_fields(string,[]ResourceLink)
}
pub fn kind() string{return 'fetch'}
pub fn initial_title() string{return 'Searching the Web'}
// Currently only the Zed Cloud provider supports this tool.
pub fn supports_provider(provider &string,cloud_provider &string) bool{return *provider==*cloud_provider}
fn emit_update(response &WebSearchResponse,mut host Host){
 count:=response.results.len
 result_text:=if count==1{'1 result'}else{'${count} results'}
 mut links:=[]ResourceLink{cap:count}
 for i in 0 .. count{
  result:=&response.results[i]
  links<<ResourceLink{title:result.title.clone(),uri:result.url.clone(),description:result.text.clone()}
 }
 host.update_fields('Searched the web: ${result_text}',links)
}
pub fn run(input &ToolInput,mut host Host) WebSearchToolOutput{
 value:=input.receive() or {return Failure{error:err.msg()}}
 host.authorize('Search the web for \`${value.query}\`',name,[value.query.clone()]) or {return Failure{error:err.msg()}}
 if !host.has_active_provider(){return Failure{error:'Web search is not available.'}}
 completion:=host.search_until_cancelled(value.query)
 match completion.status {
  .success {emit_update(&completion.response,mut host);return completion.response}
  .cancelled {return Failure{error:'Web search cancelled by user'}}
  .failed {host.update_fields('Web Search Failed',[]ResourceLink{});return Failure{error:completion.message}}
 }
}
pub fn replay(output &WebSearchToolOutput,mut host Host){
 match output{
  WebSearchResponse{emit_update(&output,mut host)}
  Failure{}
 }
}
pub fn result_content(output &WebSearchToolOutput) string{
 return match output{
  WebSearchResponse{json.encode(output)}
  Failure{output.error.clone()}
 }
}
