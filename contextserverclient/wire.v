// SPDX-License-Identifier: GPL-3.0-or-later
module contextserverclient

import json2
import strconv

// Keep the raw JSON text for serde_json::value::RawValue boundaries. The
// standard decoder validates JSON syntax without enabling JSON5 extensions.
pub fn json_value(text &string) !JsonValue {
 _:=json2.decode_standard[json2.Any](*text,strict:true)!
 return JsonValue{text:text.clone()}
}
pub fn is_null_value(value &JsonValue) bool{return value.text.trim_space()=='null'}

fn request_id_json(id &RequestId) string {
 return match id {
  int { id.str() }
  string { json2.encode(id) }
 }
}
pub fn request_id_key(id &RequestId) string {
 return match id {
  int { 'int:${id}' }
  string { 'str:${id}' }
 }
}
pub fn (request &Request['a]) encode['a]() string {
 params:=if is_null_value(request.params){''}else{',"params":${request.params.text}'}
 return '{"jsonrpc":"${json_rpc_version}","id":${request_id_json(&request.id)},"method":${json2.encode(*request.method)}${params}}'
}
pub fn (notification &Notification['a]) encode['a]() string {
 params:=if is_null_value(notification.params){''}else{',"params":${notification.params.text}'}
 return '{"jsonrpc":"${json_rpc_version}","method":${json2.encode(*notification.method)}${params}}'
}
pub fn (response &Response) encode() string {
 mut field:=''
 if response.value.is_error {
  if problem:=response.value.error_value{
   field='"error":{"message":${json2.encode(problem.message)},"code":${problem.code}}'
  }else{field='"error":null'}
 }else{
  value:=if result:=response.value.result{result.text.clone()}else{'null'}
  field='"result":${value}'
 }
 return '{"jsonrpc":"${json_rpc_version}","id":${request_id_json(&response.id)},${field}}'
}

struct WireEnvelope {
 jsonrpc string @[raw]
 id string @[raw]
 method string @[raw]
 params string @[raw]
 error string @[raw]
 result string @[raw]
}
struct WireError {
 message string @[raw]
 code string @[raw]
}
fn decode_id(raw &string) !RequestId {
 if raw.starts_with('"'){return RequestId(json2.decode_standard[string](*raw,strict:true)!)}
 return RequestId(decode_i32(raw)!)
}
fn decode_i32(raw &string) !int {
 // serde's i32 variant does not coerce floating-point or quoted numbers.
 if raw.len==0{return error('missing signed 32-bit integer')}
 for index,byte in raw.bytes(){
  if index==0 && byte==`-`{continue}
  if byte<`0`||byte>`9`{return error('expected signed 32-bit integer')}
 }
 return strconv.atoi(*raw)!
}
fn optional_raw(raw &string) ?JsonValue {
 if raw.len==0 || *raw=='null'{return none}
 return JsonValue{text:raw.clone()}
}
fn params_raw(raw &string) JsonValue {
 if raw.len==0 || *raw=='null'{return JsonValue{}}
 return JsonValue{text:raw.clone()}
}
fn decode_error(raw &string) !RpcError {
 counts:=object_field_counts(raw)!
 if duplicates(&counts,['message','code']){return error('duplicate JSON-RPC error field')}
 wire:=json2.decode_standard[WireError](*raw,strict:true)!
 message:=json2.decode_standard[string](wire.message,strict:true)!
 code:=decode_i32(&wire.code)!
 return RpcError{message:message,code:code}
}
// Serde rejects duplicate fields that belong to the struct being attempted,
// while ignoring duplicate unknown fields. Count only root object keys so the
// three independent deserialization attempts retain that exact distinction.
fn object_field_counts(text &string) !map[string]int {
 mut counts:=map[string]int{}
 mut depth:=0
 mut expecting_key:=false
 mut index:=0
 for index<text.len {
  byte:=(*text)[index]
  if byte==`"` {
   start:=index
   index++
   for index<text.len {
    if (*text)[index]==`\\`{index+=2;continue}
    if (*text)[index]==`"`{index++;break}
    index++
   }
   if depth==1 && expecting_key {
    key:=json2.decode_standard[string]((*text)[start..index],strict:true)!
    counts[key]=counts[key]+1
    expecting_key=false
   }
   continue
  }
  match byte {
   `{`,`[` {depth++;if depth==1 && byte==`{`{expecting_key=true}}
   `}`,`]` {depth--}
   `,` {if depth==1{expecting_key=true}}
   else {}
  }
  index++
 }
 return counts
}
fn duplicates(counts &map[string]int,fields []string) bool {
 for field in fields{if counts[field]>1{return true}}
 return false
}

// Source classification tries AnyRequest, AnyResponse, then AnyNotification.
// A field invalid for an earlier candidate may be ignored by a later one.
pub fn parse_message(text &string) !ParsedMessage {
 // Decode raw fields first: this both validates syntax and preserves raw
 // parameter/result spelling, including nested whitespace and number formats.
 wire:=json2.decode_standard[WireEnvelope](*text,strict:true) or {
  // Valid non-object JSON is unhandled, rather than a malformed JSON error.
  _:=json2.decode_standard[json2.Any](*text,strict:true)!
  return ParsedMessage{}
 }
 counts:=object_field_counts(text)!
 if duplicates(&counts,['jsonrpc']){return ParsedMessage{}}
 _:=json2.decode_standard[string](wire.jsonrpc,strict:true) or {return ParsedMessage{}}
 mut ids:=[]RequestId{}
 if id:=decode_id(&wire.id){ids<<id}
 mut methods:=[]string{}
 if method:=json2.decode_standard[string](wire.method,strict:true){methods<<method}
 if ids.len==1 && methods.len==1 && !duplicates(&counts,['id','method','params']) {
  return ParsedMessage{kind:.request,id:ids.pop(),method:methods[0].clone(),params:params_raw(&wire.params)}
 }
 if ids.len==1 && !duplicates(&counts,['id','error','result']) {
  if wire.error.len==0 || wire.error=='null' {
   return ParsedMessage{kind:.response,id:ids.pop(),result:optional_raw(&wire.result)}
  }
  if problem:=decode_error(&wire.error){
   return ParsedMessage{kind:.response,id:ids.pop(),result:optional_raw(&wire.result),failure:problem}
  }
 }
 if methods.len==1 && !duplicates(&counts,['method','params']) {
  // Notifications deserialize params as an ordinary Value rather than RawValue.
  params:=params_raw(&wire.params)
  _:=json2.decode_standard[json2.Any](params.text.clone(),strict:true)!
  return ParsedMessage{kind:.notification,method:methods[0].clone(),params:params}
 }
 return ParsedMessage{}
}
