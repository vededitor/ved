module lspsignaturehelp

import sync.arc

fn test_unicode_ranges_and_active_parameter_fallback() {
	registry := arc.new(LanguageRegistry{id: 7})
	help := LspSignatureHelp{
		active_parameter: 1
		signatures: [LspSignature{
			label: 'f(😀, x)'
			documentation: Documentation{kind: .markdown, value: '**call**'}
			parameters: [LspParameter{label: LabelOffsets{start: 2, end: 4}},
				LspParameter{label: ParameterText{value: 'x'}}]
		}]
	}
	result := new_signature_help(help, with_registry(registry.clone()), none) or { panic('missing signatures') }
	assert result.active_signature == 0
	assert result.signatures[0].active_parameter? == 1
	assert result.signatures[0].highlights == [Highlight{start: 8, end: 9}]
	doc := result.signatures[0].documentation() or { panic('missing doc') }
	assert doc.get().is_markdown
	doc_registry := doc.get().registry() or { panic('missing registry') }
	assert arc.ptr_eq(&registry, &doc_registry)
	label := 'f(😀, x)'
	offsets := ParameterLabel(LabelOffsets{start: 2, end: 4})
	assert parameter_range(&label, &offsets)? == Highlight{start: 2, end: 6}
	interior := ParameterLabel(LabelOffsets{start: 3, end: 4})
	assert parameter_range(&label, &interior) == none
}

fn test_empty_help_and_proto_missing_fields() {
	assert new_signature_help(LspSignatureHelp{}, RegistryOwner{}, none) == none
	proto := ProtoSignatureHelp{
		active_signature: 9
		signatures: [ProtoSignature{label: 'f(a)', parameters: [ProtoParameter{},
			ProtoParameter{label: ParameterText{value: 'a'}, documentation: ProtoDocumentation{}}]}]
	}
	result := proto_to_lsp_signature(proto)
	assert result.active_signature? == 9
	params := result.signatures[0].parameters or { panic('parameters must be Some') }
	assert params.len == 1
	assert params[0].documentation == none
}

fn test_documentation_and_signature_roundtrip() {
	for kind in [DocumentationKind.string_value, .plain_text, .markdown] {
		doc := Documentation{kind: kind, value: 'hello'}
		roundtrip := proto_to_lsp_documentation(lsp_to_proto_documentation(doc.clone())) or { panic('lost content') }
		assert roundtrip == doc
	}
	help := LspSignatureHelp{signatures: [LspSignature{label: 'f(a)', active_parameter: 0,
		parameters: [LspParameter{label: ParameterText{value: 'a'}}]}], active_signature: 0}
	assert proto_to_lsp_signature(lsp_to_proto_signature(help.clone())) == help
}
