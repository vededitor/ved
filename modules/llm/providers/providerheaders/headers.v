// SPDX-License-Identifier: GPL-3.0-or-later
module providerheaders

pub const common_reserved_header_names=['Authorization','Content-Type','Accept']
pub struct Header {pub: name string; value string}
pub interface Logger {warn(string)}
pub fn valid_header_name(name &string) bool {
 if name.len==0{return false}
 for b in name.bytes(){
  if (b>=65&&b<=90)||(b>=97&&b<=122)||(b>=48&&b<=57)||b in [u8(33),35,36,37,38,39,42,43,45,46,94,95,96,124,126]{continue}
  return false
 }
 return true
}
pub fn valid_header_value(value &string) bool{
 // Match HTTP header value rules: tab, visible ASCII, and obs-text are
 // allowed; control bytes (including CR/LF) are rejected.
 for b in value.bytes(){if b==127||(b<32&&b!=9){return false}}
 return true
}
// Validate at settings-load time and discard reserved or malformed entries.
// Warnings deliberately omit header values, which can contain credentials.
pub fn resolve_custom_headers(provider_name &string,settings &map[string]string,reserved_header_names &[]string,logger &Logger) []Header{
 mut result:=[]Header{}
 for name,value in settings{
  lower:=name.to_lower()
  mut reserved:=false
  for key in common_reserved_header_names{
   if lower==key.to_lower(){reserved=true;break}
  }
  if !reserved{
   for key in reserved_header_names{if lower==key.to_lower(){reserved=true;break}}
  }
  if reserved{
   logger.warn('ignoring custom ${*provider_name} header ${name}: managed by Zed and cannot be overridden')
   continue
  }
  if !valid_header_name(&name){logger.warn('ignoring custom ${*provider_name} header ${name}: invalid header name');continue}
  if !valid_header_value(&value){logger.warn('ignoring custom ${*provider_name} header ${name}: invalid header value');continue}
  result<<Header{name:lower,value:value.clone()}
 }
 return result
}
