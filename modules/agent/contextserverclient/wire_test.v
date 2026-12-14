// vtest vflags: -ownership
module contextserverclient

fn test_wire_raw_values_and_escaped_request_notification_encoding() {
 raw:=' { "nested": [1, 2], "text":"a\\n\\\"b" } '
 value:=json_value(&raw) or {panic(err)}
 assert value.text==raw
 null_text:=' \nnull\t'
 null_value:=json_value(&null_text) or {panic(err)}
 assert is_null_value(&null_value)
 method:='tools/"call\\read\n'
 request:=Request{id:RequestId('1'),method:&method,params:&value}
 encoded:=request.encode()
 decoded:=parse_message(&encoded) or {panic(err)}
 assert decoded.kind==.request && decoded.method==method
 assert decoded.id is string
 if decoded.id is string{assert decoded.id=='1'}
 assert decoded.params.text==raw.trim_space()
 notification:=Notification{method:&method,params:&null_value}.encode()
 assert !notification.contains('params')
 parsed:=parse_message(&notification) or {panic(err)}
 assert parsed.kind==.notification && is_null_value(&parsed.params)
 for invalid in ['', '{', '{"a":1,}', 'NaN', 'null true', '{a:1}', '[1,]'] {
  if _:=json_value(&invalid){assert false,'accepted invalid JSON ${invalid}'}
 }
}
fn test_wire_request_response_notification_precedence_and_nulls() {
 both:='{"jsonrpc":"2.0","id":7,"method":"ping","params":null,"result":42,"error":false}'
 request:=parse_message(&both) or {panic(err)}
 assert request.kind==.request && is_null_value(&request.params)
 // An invalid method disqualifies only the request; responses ignore it.
 response_text:='{"jsonrpc":"other","id":7,"method":3,"result": { "ok":true } }'
 response:=parse_message(&response_text) or {panic(err)}
 assert response.kind==.response
 result:=response.result or {panic('result')}
 assert result.text=='{ "ok":true }'
 // A malformed id is ignored when the notification candidate is tried.
 notification_text:='{"jsonrpc":"2.0","id":1.5,"method":"changed","params":[1,2]}'
 notification:=parse_message(&notification_text) or {panic(err)}
 assert notification.kind==.notification && notification.params.text=='[1,2]'
 for source in ['{"jsonrpc":"2.0","id":1}', '{"jsonrpc":"2.0","id":"x","result":null,"error":null}'] {
  parsed:=parse_message(&source) or {panic(err)}
  assert parsed.kind==.response && parsed.result==none && parsed.failure==none
 }
 for source in ['[]','null','7','"hello"','{}','{"id":1,"result":1}','{"jsonrpc":2,"method":"x"}','{"jsonrpc":"2.0","id":null}'] {
  assert (parse_message(&source) or {panic(err)}).kind==.unhandled
 }
}
fn test_wire_ids_are_distinct_and_i32_checked() {
 number:=RequestId(12);text:=RequestId('12');prefix:=RequestId('int:12')
 assert request_id_key(&number)!=request_id_key(&text)
 assert request_id_key(&number)!=request_id_key(&prefix)
 for id in ['-2147483648','2147483647','"-2147483648"','""'] {
  raw:='{"jsonrpc":"2.0","id":${id},"result":true}'
  assert (parse_message(&raw) or {panic(err)}).kind==.response
 }
 for id in ['-2147483649','2147483648','1.0','1e0','true','null','{}'] {
  raw:='{"jsonrpc":"2.0","id":${id},"result":true}'
  assert (parse_message(&raw) or {panic(err)}).kind==.unhandled
 }
}
fn test_wire_result_error_serialization_and_validation() {
 value:=JsonValue{text:'{"items":[1,2]}'}
 success:=Response{id:RequestId(5),value:CspResult{result:value}}.encode()
 parsed:=parse_message(&success) or {panic(err)}
 assert parsed.kind==.response && (parsed.result or {panic('result')}).text=='{"items":[1,2]}'
 failure:=Response{id:RequestId('request'),value:CspResult{is_error:true,error_value:RpcError{message:'bad "request"',code:-32602}}}.encode()
 error_message:=parse_message(&failure) or {panic(err)}
 problem:=error_message.failure or {panic('error')}
 assert problem.code==-32602 && problem.message=='bad "request"'
 assert Response{id:RequestId(1),value:CspResult{is_error:true}}.encode().ends_with('"error":null}')
 assert Response{id:RequestId(1)}.encode().ends_with('"result":null}')
 for error_value in ['false','[]','{}','{"code":-1}','{"message":"x"}','{"message":3,"code":-1}','{"message":"x","code":1.5}','{"message":"x","code":2147483648}'] {
  raw:='{"jsonrpc":"2.0","id":1,"error":${error_value}}'
  assert (parse_message(&raw) or {panic(err)}).kind==.unhandled
 }
}
fn test_wire_duplicate_known_fields_reject_only_relevant_candidates() {
 // Request fails on a duplicate method, response ignores method entirely.
 response:='{"jsonrpc":"2.0","id":1,"method":"a","method":"b","result":true}'
 assert (parse_message(&response) or {panic(err)}).kind==.response
 // Request and response fail on duplicate ids; notification ignores ids.
 notification:='{"jsonrpc":"2.0","id":1,"id":2,"method":"notify"}'
 assert (parse_message(&notification) or {panic(err)}).kind==.notification
 for raw in ['{"jsonrpc":"2.0","jsonrpc":"2.0","method":"x"}', '{"jsonrpc":"2.0","id":1,"result":1,"result":2}', '{"jsonrpc":"2.0","id":1,"error":{"code":1,"code":2,"message":"x"}}'] {
  assert (parse_message(&raw) or {panic(err)}).kind==.unhandled
 }
 // Escaped key spelling and nested keys are decoded and counted correctly.
 raw:='{"jsonrpc":"2.0","id":1,"i\\u0064":2,"method":"n","params":{"id":1,"id":2}}'
 assert (parse_message(&raw) or {panic(err)}).kind==.notification
}
