// SPDX-License-Identifier: GPL-3.0-or-later
module lspemmetext

pub const emmet_server_name='emmet-language-server'
pub const method='emmet/expandAbbreviation'
pub struct EmmetOutputOptions implements IClone {
pub:
 indent string @[json:'output.indent']
 base_indent string @[json:'output.baseIndent']
 comment_enabled ?bool @[json:'comment.enabled']
 bem_enabled ?bool @[json:'bem.enabled']
 inline_break ?u32 @[json:'output.inlineBreak']
}
pub struct ExpandAbbreviationOptions implements IClone {
pub:
 text ?[]string
 options EmmetOutputOptions
}
pub struct ExpandAbbreviationParams implements IClone {
pub:
 abbreviation string
 language string
 options ExpandAbbreviationOptions
}
pub struct ExpandAbbreviation implements IClone {
pub:
 abbreviation string
 text ?[]string
 language string
 server_id u64
 indent string
 base_indent string
 comment_filter bool
 bem_filter bool
}
pub fn (command &ExpandAbbreviation) display_name() string{return 'Expand Emmet abbreviation'}
pub fn (command &ExpandAbbreviation) check_capabilities() bool{return true}
pub fn (command &ExpandAbbreviation) language_server_to_query() u64{return command.server_id}
pub fn (command &ExpandAbbreviation) to_lsp(server_name &string) !ExpandAbbreviationParams {
 if *server_name!=emmet_server_name{return error('cannot expand Emmet abbreviations with the ${*server_name} server')}
 multiline:=if text:=command.text{text.len>1}else{false}
 return ExpandAbbreviationParams{abbreviation:command.abbreviation.clone(),language:command.language.clone(),options:ExpandAbbreviationOptions{
  text:command.text.clone(),options:EmmetOutputOptions{
   indent:command.indent.clone(),base_indent:command.base_indent.clone(),
   comment_enabled:if command.comment_filter{?bool(true)}else{none},
   bem_enabled:if command.bem_filter{?bool(true)}else{none},
   inline_break:if multiline{?u32(1)}else{none}
  }
 }}
}
pub fn response_from_lsp(message ?string) ?string{
 value:=message or {return none}
 if value.len==0{return none}
 return value
}
pub struct ProtoRequest implements IClone {
pub:
 project_id u64
 buffer_id u64
 abbreviation string
 text []string
 language string
 server_id u64
 indent string
 base_indent string
 comment_filter bool
 bem_filter bool
}
pub fn (command &ExpandAbbreviation) to_proto(project_id u64,buffer_id u64) ProtoRequest{
 return ProtoRequest{project_id:project_id,buffer_id:buffer_id,abbreviation:command.abbreviation.clone(),text:command.text.clone() or {[]string{}},language:command.language.clone(),server_id:command.server_id,indent:command.indent.clone(),base_indent:command.base_indent.clone(),comment_filter:command.comment_filter,bem_filter:command.bem_filter}
}
pub fn from_proto(message ProtoRequest) ExpandAbbreviation{
 return ExpandAbbreviation{abbreviation:message.abbreviation,text:if message.text.len>0{?[]string(message.text)}else{none},language:message.language,server_id:message.server_id,indent:message.indent,base_indent:message.base_indent,comment_filter:message.comment_filter,bem_filter:message.bem_filter}
}
pub struct ProtoResponse {pub: expansion ?string}
pub fn response_to_proto(response ?string) ProtoResponse{return ProtoResponse{expansion:response}}
pub fn response_from_proto(message ProtoResponse) ?string{return response_from_lsp(message.expansion)}
pub fn buffer_id_from_proto(message &ProtoRequest) !u64{
 if message.buffer_id==0{return error('invalid buffer ID')}
 return message.buffer_id
}
