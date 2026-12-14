module enumvariantdropdown

fn test_title_case_boundaries() {
 assert to_title_case(&'some-value') == 'Some Value'
 assert to_title_case(&'HTTPServer') == 'Http Server'
 assert to_title_case(&'camelCase') == 'Camel Case'
}
