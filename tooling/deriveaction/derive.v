// SPDX-License-Identifier: Apache-2.0
module deriveaction

import strings
import json2
import modules.gpui.gpuiactions as actions

// V uses typed metadata and a registration adapter rather than Rust
// procedural-macro token streams. The parser supplies action attributes.
pub struct Attribute implements IClone {pub: key string; value string; values []string}
pub struct DeriveInput {pub: type_name string; unit_struct bool; attrs []Attribute; docs []string}
pub struct Definition implements IClone {
pub:
 full_name string
 type_name string
 no_json bool
 no_register bool
 unit_struct bool
 aliases []string
 deprecation ?string
 documentation ?string
}
pub fn derive_action(input &DeriveInput) !Definition {
 mut name:=input.type_name.clone()
 mut namespace:=''
 mut no_json:=false
 mut no_register:=false
 mut aliases:=[]string{}
 mut deprecated:=?string(none)
 mut seen:=map[string]bool{}
 for i in 0 .. input.attrs.len{
  attr:=&input.attrs[i]
  if attr.key in seen{return error("'${attr.key}' argument specified multiple times")}
  seen[attr.key]=true
  match attr.key{
   'name'{name=attr.value.clone()}
   'namespace'{namespace=attr.value.clone()}
   'no_json'{no_json=true}
   'no_register'{no_register=true}
   'deprecated_aliases'{aliases=attr.values.clone()}
   'deprecated'{deprecated=attr.value.clone()}
   else{return error("'${attr.key}' argument not recognized")}
  }
 }
 if name.contains('::'){return error('action name must not contain ::; specify namespace instead')}
 full_name:=if namespace.len>0{'${namespace}::${name}'}else{name}
 mut doc:=strings.new_builder(256)
 for line in input.docs{doc.writeln(line.trim_space())}
 doc_text:=doc.str().trim_space()
 return Definition{full_name:full_name,type_name:input.type_name.clone(),no_json:no_json,no_register:no_register,unit_struct:input.unit_struct,aliases:aliases,deprecation:deprecated,documentation:if input.docs.len>0{?string(doc_text)}else{none}}
}
pub interface Codec {
 build_unit(&string) !actions.Action
 build_json(&string,json2.Any) !actions.Action
 schema(&string) ?string
}
pub fn (definition &Definition) build(value json2.Any,codec &Codec) !actions.Action {
 if definition.no_json{return error('${definition.full_name} cannot be built from JSON')}
 if definition.unit_struct{return codec.build_unit(&definition.type_name)}
 return codec.build_json(&definition.type_name,value)
}
pub fn (definition &Definition) action_json_schema(codec &Codec) ?string {
 if definition.no_json||definition.unit_struct{return none}
 return codec.schema(&definition.type_name)
}
pub interface Registry {mut: register(Definition)}
pub fn (definition &Definition) register(mut registry Registry) {
 if !definition.no_register{registry.register(definition.clone())}
}
pub fn (definition &Definition) name_for_type() string {return definition.full_name.clone()}
pub fn (definition &Definition) deprecated_aliases() []string {return definition.aliases.clone()}
pub fn (definition &Definition) deprecation_message() ?string {return definition.deprecation.clone()}
pub fn (definition &Definition) docs() ?string {return definition.documentation.clone()}
