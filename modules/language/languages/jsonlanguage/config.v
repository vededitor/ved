module jsonlanguage

import encoding.utf8
import modules.foundation.utilcore

pub fn unquote_filter_texts(mut items []CompletionItem) {
 for mut item in items {
  filter := completion_filter(item)
  if filter.starts_with('"') {
   if unquoted := decode_json_string(&filter) { item.filter_text=unquoted }
  }
 }
}
fn completion_filter(item &CompletionItem) string {
 if filter := item.filter_text { return filter.clone() }
 return item.label.clone()
}
fn decode_json_string(text &string) ?string {
 if text.len < 2 || (*text)[0] != `"` || !utf8.validate_str(*text) { return none }
 mut output:=[]u8{}
 mut index:=1
 for index < text.len {
  byte:=(*text)[index]
  index++
  if byte == `"` {
   for index < text.len {
    if (*text)[index] !in [u8(9),10,13,32] { return none }
    index++
   }
   return output.bytestr()
  }
  if byte < 32 { return none }
  if byte != `\\` { output << byte; continue }
  if index >= text.len { return none }
  escaped:=(*text)[index]
  index++
  match escaped {
   `"`,`\\`,`/` { output << escaped }
   `b` { output << u8(8) }
   `f` { output << u8(12) }
   `n` { output << u8(10) }
   `r` { output << u8(13) }
   `t` { output << u8(9) }
   `u` {
    mut code:=hex_quad(text,index) or { return none }
    index+=4
    if code >= 0xd800 && code <= 0xdbff {
     if index+6 > text.len || (*text)[index] != `\\` || (*text)[index+1] != `u` { return none }
     low:=hex_quad(text,index+2) or { return none }
     if low < 0xdc00 || low > 0xdfff { return none }
     code=0x10000+(code-0xd800)*0x400+(low-0xdc00)
     index+=6
    } else if code >= 0xdc00 && code <= 0xdfff { return none }
    encoded:=rune(code).str()
    for character in encoded { output << character }
   }
   else { return none }
  }
 }
 return none
}
fn hex_quad(text &string,start int) ?u32 {
 if start+4 > text.len { return none }
 mut value:=u32(0)
 for index in start .. start+4 {
  byte:=(*text)[index]
  digit:=if byte >= `0` && byte <= `9` { u32(byte-`0`) } else if byte >= `a` && byte <= `f` { u32(byte-`a`+10) } else if byte >= `A` && byte <= `F` { u32(byte-`A`+10) } else { return none }
  value=value*16+digit
 }
 return value
}

pub fn json_schema_proxy_settings(proxy ?string) ?utilcore.Json {
 if value := proxy { return object_value({'http':object_value({'proxy':string_value(value)})}) }
 return none
}
pub fn worktree_root(delegate &Handle,settings ?utilcore.Json,mut api WorkspaceApi) ?utilcore.Json {
 value:=settings or { return none }
 mut result:=value.clone()
 if result.kind != .object || 'json' !in result.properties { return result }
 mut config:=result.properties['json'].clone()
 if config.kind != .object || 'schemas' !in config.properties { return result }
 schemas:=config.properties['schemas'].clone()
 if schemas.kind != .array { return result }
 mut revised:=[]utilcore.Json{}
 for schema in &schemas.items {
  mut entry:=schema.clone()
  if entry.kind == .object && 'url' in entry.properties {
   url:=entry.properties['url'].clone()
   if url.kind == .string && (url.text.starts_with('.') || url.text.starts_with('~')) {
    entry.properties['url']=string_value(api.resolve_relative_path(delegate.id(),url.text.clone()))
   }
  }
  revised << entry
 }
 config.properties['schemas']=array_value(revised)
 result.properties['json']=config
 return result
}
pub struct WorkspaceJob implements Owned, Drop {
mut:
 adapter JsonLspAdapter
 delegate Handle
 requested_uri ?Uri
 windows bool
 released bool
}
pub fn (mut job WorkspaceJob) drop() {
 if job.released { return }
 job.released=true
 job.adapter.drop()
 job.delegate.drop()
 drop_owned(job.requested_uri)
}

pub fn (adapter JsonLspAdapter) workspace_configuration(delegate Handle,requested_uri ?Uri,windows bool) WorkspaceJob {
 return WorkspaceJob{adapter:adapter,delegate:delegate,requested_uri:requested_uri,windows:windows}
}
pub fn (job WorkspaceJob) execute(mut api WorkspaceApi) utilcore.Json {
 mut owner:=job
 defer { owner.drop() }
 return owner.run(mut api)
}
fn (job &WorkspaceJob) run(mut api WorkspaceApi) utilcore.Json {
 mut relative:=''
 if uri := job.requested_uri {
  if uri.scheme == 'file' {
   if requested := uri.file_path {
    root:=api.worktree_root(job.delegate.id())
    relative=relative_in_worktree(&requested,&root,job.windows)
   }
  }
 }
 location:=SettingsLocation{worktree_id:api.worktree_id(job.delegate.id()),path:relative}
 schemas:=api.all_schema_file_associations(job.adapter.languages.id(),location)
 mut config:=object_value({'json':object_value({'format':object_value({'enable':boolean_value(true)}),'validate':object_value({'enable':boolean_value(true)}),'schemas':schemas})})
 if proxy := json_schema_proxy_settings(api.proxy()) { utilcore.merge_json_value_into(proxy,mut config) }
 name:=job.adapter.name()
 if settings := api.language_server_settings(job.delegate.id(),&name) {
  if overrides := worktree_root(&job.delegate,settings,mut api) { utilcore.union_json_value_into(overrides,mut config) }
 }
 return config
}
fn path_components(path &string,windows bool) []string {
 normalized:=if windows { path.replace('\\','/') } else { path.clone() }
 mut result:=[]string{}
 if normalized.starts_with('/') { result << '/'.to_owned() }
 for component in normalized.split('/') {
  if component.len == 0 || component == '.' { continue }
  result << component.clone()
 }
 return result
}
fn relative_in_worktree(requested &string,root &string,windows bool) string {
 child:=path_components(requested,windows)
 parent:=path_components(root,windows)
 if child.len < parent.len { return ''.to_owned() }
 for index in 0 .. parent.len { if child[index] != parent[index] { return ''.to_owned() } }
 mut relative:=[]string{}
 for index in parent.len .. child.len {
  // RelPath normalizes parent components, rejecting only parents that escape.
  if child[index] == '..' {
   if relative.len == 0 { return ''.to_owned() }
   drop_owned(relative.pop())
  } else { relative << child[index].clone() }
 }
 result:=relative.join('/')
 return if utf8.validate_str(result) { result } else { ''.to_owned() }
}
