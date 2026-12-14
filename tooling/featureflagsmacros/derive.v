// SPDX-License-Identifier: GPL-3.0-or-later
module featureflagsmacros

import strings

// Derives feature flag values for a unit-only enum. Exactly one variant
// must be marked default: it is the "on" value and the fallback from wire.
// V does not run Rust proc macros. Expand validates typed enum metadata and
// returns a descriptor that supplies the generated methods; generate_v
// additionally emits ordinary V functions for the specified enum.
pub struct Variant {
pub:
 source_name string
 v_name string
 unit bool=true
 has_default bool
}
pub struct DeriveInput {
pub:
 is_enum bool
 name string
 variants []Variant
}
pub struct VariantValue implements IClone {
pub:
 source_name string
 v_name string
 override_key string
 label string
}
pub struct Definition {
pub:
 name string
 variants []VariantValue
 default_index int
}

// Converts PascalCase into lowercase kebab-case. Match the source's actual
// loop: every ASCII uppercase character after the first starts a new word.
// The source's acronym example does not agree with its implementation.
pub fn to_kebab_case(ident &string) string {
 mut out:=strings.new_builder(ident.len+4)
 for i,ch in ident.bytes() {
  if ch>=65 && ch<=90 {
   if i!=0{out.write_u8(45)}
   out.write_u8(ch+32)
  }else{out.write_u8(ch)}
 }
 return out.str()
}
// Converts PascalCase identifiers to space-separated display labels.
pub fn to_space_separated(ident &string) string {
 mut out:=strings.new_builder(ident.len+4)
 for i,ch in ident.bytes() {
  if ch>=65 && ch<=90 && i!=0{out.write_u8(32)}
  out.write_u8(ch)
 }
 return out.str()
}
pub fn has_default_attr(variant &Variant) bool {return variant.has_default}
pub fn expand(input &DeriveInput) !Definition {
 if !input.is_enum{return error('EnumFeatureFlag can only be derived for enums')}
 if input.variants.len==0{return error('EnumFeatureFlag requires at least one variant')}
 mut default_index:=-1
 mut values:=[]VariantValue{}
 for i in 0 .. input.variants.len {
  variant:=&input.variants[i]
  if !variant.unit{return error('EnumFeatureFlag only supports unit variants (no fields)')}
  if has_default_attr(variant) {
   if default_index>=0{return error('only one variant may be marked with @[default]')}
   default_index=i
  }
  values << VariantValue{source_name:variant.source_name.clone(),v_name:variant.v_name.clone(),override_key:to_kebab_case(&variant.source_name),label:to_space_separated(&variant.source_name)}
 }
 if default_index<0{return error('EnumFeatureFlag requires exactly one variant to be marked with @[default]')}
 return Definition{name:input.name.clone(),variants:values,default_index:default_index}
}
pub fn derive_enum_feature_flag(input &DeriveInput) !Definition {return expand(input)}
// Every variant in source order.
pub fn (definition &Definition) all_variants() []VariantValue {return definition.variants.clone()}
pub fn (definition &Definition) override_key(index int) ?string {
 if index<0||index>=definition.variants.len{return none}
 return definition.variants[index].override_key.clone()
}
pub fn (definition &Definition) label(index int) ?string {
 if index<0||index>=definition.variants.len{return none}
 return definition.variants[index].label.clone()
}
// The wire format conveys presence, not a variant.
pub fn (definition &Definition) from_wire(_ &string) int {return definition.default_index}
fn valid_ident(name &string) bool {
 if name.len==0{return false}
 for i,ch in name.bytes(){
  if !(ch==95||ch>=65&&ch<=90||ch>=97&&ch<=122||i>0&&ch>=48&&ch<=57){return false}
 }
 return true
}
pub fn (definition &Definition) generate_v() !string {
 if !valid_ident(&definition.name){return error('invalid V enum name')}
 for variant in definition.variants {
  if !valid_ident(&variant.v_name)||!valid_ident(&variant.source_name){return error('invalid enum variant name')}
 }
 name:=definition.name.clone()
 default_name:=definition.variants[definition.default_index].v_name.clone()
 mut out:=strings.new_builder(1024)
 out.writeln('pub fn ${name}.default_value() ${name} { return .${default_name} }')
 out.writeln('pub fn ${name}.from_wire(_ &string) ?${name} { return ${name}.${default_name} }')
 out.writeln('pub fn ${name}.all_variants() []${name} {')
 mut variants:=[]string{}
 for variant in definition.variants {variants << '${name}.${variant.v_name}'}
 out.writeln('    return [${variants.join(", ")}]')
 out.writeln('}')
 for method in ['override_key','label'] {
  out.writeln('pub fn (value ${name}) ${method}() string {')
  out.writeln('    return match value {')
  for variant in definition.variants {
   text:=if method=='label'{variant.label.clone()}else{variant.override_key.clone()}
   out.writeln("        .${variant.v_name} { '${text}' }")
  }
  out.writeln('    }')
  out.writeln('}')
 }
 return out.str()
}
