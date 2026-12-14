module featureflagsmacros

fn test_case_conversion() {
 assert to_kebab_case(&'HTTPServer') == 'h-t-t-p-server'
 assert to_space_separated(&'FastMode') == 'Fast Mode'
}

fn test_default_variant_and_wire_fallback() ! {
 input := DeriveInput{is_enum:true,name:'Intensity',variants:[
  Variant{source_name:'Low',v_name:'low',has_default:true},
  Variant{source_name:'High',v_name:'high'}
 ]}
 definition := expand(&input)!
 assert definition.default_index == 0
 assert definition.from_wire(&'anything') == 0
 key := definition.override_key(1) or {panic('missing variant')}
 assert key == 'high'
}

fn test_missing_default_is_rejected() {
 input := DeriveInput{is_enum:true,name:'Intensity',variants:[Variant{source_name:'Low',v_name:'low'}]}
 _ := expand(&input) or {
  assert err.msg().contains('exactly one')
  return
 }
 assert false
}
