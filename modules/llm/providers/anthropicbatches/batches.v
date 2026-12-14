// SPDX-License-Identifier: GPL-3.0-or-later
module anthropicbatches

import json2
import json
import modules.llm.providers.anthropicclient as client

pub struct BatchRequest {pub: custom_id string; params client.Request}
pub struct CreateBatchRequest {pub: requests []BatchRequest}
pub struct MessageBatchRequestCounts {pub: processing u64; succeeded u64; errored u64; canceled u64; expired u64}
pub struct MessageBatch implements IClone {
pub:
 id string
 batch_type string @[json:'type']
 processing_status string
 request_counts MessageBatchRequestCounts
 ended_at ?string
 created_at string
 expires_at string
 archived_at ?string
 cancel_initiated_at ?string
 results_url ?string
}
pub struct BatchErrorResponse {pub: response_type string; error client.ApiError}
pub struct Succeeded {pub: message client.Response}
pub struct Errored {pub: error BatchErrorResponse}
pub struct Canceled {}
pub struct Expired {}
pub type BatchResult = Succeeded | Errored | Canceled | Expired
pub struct BatchIndividualResponse {pub: custom_id string; result BatchResult}
pub struct Request {pub: method string; url string; headers map[string]string; body string}
pub struct Response {pub: status int; headers client.Headers; body string}
pub interface Transport {
 send(Request) !Response
 // Existing Anthropic codecs preserve tagged response and error schemas.
 encode_create_batch(CreateBatchRequest) !string
 decode_message(json2.Any) !client.Response
 decode_error(json2.Any) !BatchErrorResponse
 handle_error_response(Response) IError
}
fn request(api_url &string,api_key &string,suffix &string,method string,body string) Request{
 mut headers:={'Anthropic-Version':'2023-06-01','X-Api-Key':api_key.trim_space()}
 if method=='POST'{headers['Content-Type']='application/json'}
 return Request{method:method,url:'${*api_url}/v1/messages/batches${*suffix}',headers:headers,body:body}
}
fn send(http &Transport,req Request) !Response{
 response:=http.send(req)!
 if response.status<200||response.status>=300{return http.handle_error_response(response)}
 return response
}
pub fn create_batch(http &Transport,api_url &string,api_key &string,value CreateBatchRequest) !MessageBatch{
 body:=http.encode_create_batch(value)!
 response:=send(http,request(api_url,api_key,&'', 'POST',body))!
 return json.decode(MessageBatch,response.body)
}
pub fn retrieve_batch(http &Transport,api_url &string,api_key &string,id &string) !MessageBatch{
 suffix:='/${*id}'
 response:=send(http,request(api_url,api_key,&suffix,'GET',''))!
 return json.decode(MessageBatch,response.body)
}
pub fn decode_individual(line &string,http &Transport) !BatchIndividualResponse{
 parsed:=json2.raw_decode(*line)!
 root:=parsed.as_map()
 custom_id:=root['custom_id'] or {return error('missing custom_id')}
 value:=root['result'] or {return error('missing result')}
 data:=value.as_map()
 kind:=data['type'] or {return error('missing result type')}
 result:=match kind.str(){
  'succeeded'{BatchResult(Succeeded{message:http.decode_message(data['message'] or {return error('missing message')})!})}
  'errored'{BatchResult(Errored{error:http.decode_error(data['error'] or {return error('missing error')})!})}
  'canceled'{BatchResult(Canceled{})}
  'expired'{BatchResult(Expired{})}
  else{return error('unknown batch result type')}
 }
 return BatchIndividualResponse{custom_id:custom_id.str(),result:result}
}
pub fn retrieve_batch_results(http &Transport,api_url &string,api_key &string,id &string) ![]BatchIndividualResponse{
 suffix:='/${*id}/results'
 response:=send(http,request(api_url,api_key,&suffix,'GET',''))!
 mut results:=[]BatchIndividualResponse{}
 for line in response.body.split_into_lines(){
  if line.trim_space().len==0{continue}
  results<<decode_individual(&line,http)!
 }
 return results
}
