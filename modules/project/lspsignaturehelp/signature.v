module lspsignaturehelp

import sync.arc

pub enum DocumentationKind {
	string_value
	plain_text
	markdown
}

pub struct Documentation implements IClone {
pub:
	kind DocumentationKind
	value string
}

pub struct ParameterText implements IClone {
pub:
	value string
}

pub struct LabelOffsets {
pub:
	start u32
	end u32
}

pub type ParameterLabel = LabelOffsets | ParameterText

pub struct LspParameter implements IClone {
pub:
	label ParameterLabel
	documentation ?Documentation
}

pub struct LspSignature implements IClone {
pub:
	label string
	documentation ?Documentation
	parameters ?[]LspParameter
	active_parameter ?u32
}

pub struct LspSignatureHelp implements IClone {
pub:
	signatures []LspSignature
	active_signature ?u32
	active_parameter ?u32
}

pub struct ProtoDocumentation implements IClone {
pub:
	content ?Documentation
}

pub struct ProtoParameter implements IClone {
pub:
	label ?ParameterLabel
	documentation ?ProtoDocumentation
}

pub struct ProtoSignature implements IClone {
pub:
	label string
	documentation ?ProtoDocumentation
	parameters []ProtoParameter
	active_parameter ?u32
}

pub struct ProtoSignatureHelp implements IClone {
pub:
	signatures []ProtoSignature
	active_signature ?u32
	active_parameter ?u32
}

// LanguageRegistry and Markdown stand in for the sibling language/GPUI entities.
// Their Arc handles retain one shared allocation rather than copying entities.
pub struct LanguageRegistry {
pub:
	id u64
}

pub struct Markdown {
	registry_owner RegistryOwner
pub:
	text string
	is_markdown bool
}

pub struct Highlight {
pub:
	start int
	end int
	font_weight int = 800
}

pub struct ParameterInfo implements IClone {
	documentation_handles []arc.Arc[Markdown]
}

pub struct SignatureHelpData implements IClone {
	documentation_handles []arc.Arc[Markdown]
pub:
	label string
	highlights []Highlight
	active_parameter ?int
	parameters []ParameterInfo
}

pub struct SignatureHelp {
pub:
	active_signature int
	signatures []SignatureHelpData
	original_data LspSignatureHelp
}

pub fn documentation_to_markdown(documentation &Documentation,
	registry RegistryOwner) arc.Arc[Markdown] {
	if documentation.kind == .markdown {
		return arc.new(Markdown{text: documentation.value.clone(), is_markdown: true, registry_owner: registry})
	}
	return arc.new(Markdown{text: documentation.value.clone()})
}

pub struct RegistryOwner {
 values []arc.Arc[LanguageRegistry]
}

pub fn with_registry(owner arc.Arc[LanguageRegistry]) RegistryOwner {
 return RegistryOwner{values: [owner]}
}

pub fn (registry &RegistryOwner) clone() RegistryOwner {
 mut values := []arc.Arc[LanguageRegistry]{cap: registry.values.len}
 for i in 0 .. registry.values.len { values << registry.values[i].clone() }
 return RegistryOwner{values: values}
}

fn make_documentation[T](source &T, registry &RegistryOwner) []arc.Arc[Markdown] {
 mut result := []arc.Arc[Markdown]{}
 if value := source.documentation { result << documentation_to_markdown(&value, registry.clone()) }
 return result
}

fn parameter_range(label &string, parameter &ParameterLabel) ?Highlight {
	match parameter {
		ParameterText {
			start := label.index(parameter.value) or { return none }
			return Highlight{start: start, end: start + parameter.value.len}
		}
		LabelOffsets {
			if parameter.start >= parameter.end {
				return none
			}
			mut offset16 := u32(0)
			mut offset8 := 0
			mut start := -1
			// LSP ranges use UTF-16 code units; displayed highlights use byte offsets.
			// Match char_indices exactly: the terminal byte offset is not an item.
			for character in label.runes() {
				if start < 0 && offset16 == parameter.start {
					start = offset8
				} else if start >= 0 && offset16 == parameter.end {
					return Highlight{start: start, end: offset8}
				}
				offset16 += if character > 0xffff { u32(2) } else { u32(1) }
				offset8 += character.str().len
			}
			return none
		}
	}
}

pub fn new_signature_help(help LspSignatureHelp, registry RegistryOwner,
	server_id ?u64) ?SignatureHelp {
	if help.signatures.len == 0 {
		return none
	}
	registry_owner := registry
	active := int(help.active_signature or { 0 })
	mut signatures := []SignatureHelpData{cap: help.signatures.cap}
	for signature in &help.signatures {
		active_parameter := int(signature.active_parameter or { help.active_parameter or { 0 } })
		mut highlights := []Highlight{}
		mut parameters := []ParameterInfo{}
		if source_parameters := signature.parameters {
			for index, parameter in source_parameters {
				if parameter.label is LabelOffsets && parameter.label.start >= parameter.label.end {
					// The log backend is an external service; preserve the diagnostic.
					eprintln('language server ${server_id} produced invalid parameter label range: ${parameter.label.start}..${parameter.label.end}')
				}
				if label_range := parameter_range(&signature.label, &parameter.label) {
					if index == active_parameter {
						highlights << label_range
					}
				}
				parameters << ParameterInfo{documentation_handles: make_documentation(&parameter, &registry_owner)}
			}
		}
		signatures << SignatureHelpData{
			label: signature.label.clone()
			documentation_handles: make_documentation(signature, &registry_owner)
			highlights: highlights
			active_parameter: active_parameter
			parameters: parameters
		}
	}
	return SignatureHelp{active_signature: active, signatures: signatures, original_data: help}
}

pub fn lsp_to_proto_documentation(documentation Documentation) ProtoDocumentation {
	return ProtoDocumentation{content: documentation}
}

pub fn proto_to_lsp_documentation(documentation ProtoDocumentation) ?Documentation {
	return documentation.content
}

fn doc_to_proto[T](source &T) ?ProtoDocumentation {
 mut result := ?ProtoDocumentation(none)
 if value := source.documentation { result = lsp_to_proto_documentation(value.clone()) }
 return result
}

fn doc_to_lsp[T](source &T) ?Documentation {
 mut result := ?Documentation(none)
 if value := source.documentation { result = proto_to_lsp_documentation(value.clone()) }
 return result
}

pub fn lsp_to_proto_signature(help LspSignatureHelp) ProtoSignatureHelp {
	mut signatures := []ProtoSignature{cap: help.signatures.len}
	for signature in &help.signatures {
		mut parameters := []ProtoParameter{}
		if source_parameters := signature.parameters {
			for parameter in source_parameters {
				parameters << ProtoParameter{label: parameter.label, documentation: doc_to_proto(&parameter)}
			}
		}
		signatures << ProtoSignature{label: signature.label.clone(), documentation: doc_to_proto(signature),
			parameters: parameters, active_parameter: signature.active_parameter}
	}
	return ProtoSignatureHelp{signatures: signatures, active_signature: help.active_signature,
		active_parameter: help.active_parameter}
}

pub fn proto_to_lsp_signature(help ProtoSignatureHelp) LspSignatureHelp {
	mut signatures := []LspSignature{cap: help.signatures.len}
	for signature in &help.signatures {
		mut parameters := []LspParameter{}
		for parameter in &signature.parameters {
			if label := parameter.label {
				parameters << LspParameter{label: label, documentation: doc_to_lsp(parameter)}
			}
		}
		signatures << LspSignature{label: signature.label.clone(), documentation: doc_to_lsp(signature),
			parameters: parameters, active_parameter: signature.active_parameter}
	}
	return LspSignatureHelp{signatures: signatures, active_signature: help.active_signature,
		active_parameter: help.active_parameter}
}

// Accessors retain shared handles without moving a borrowed storage projection.
pub fn (data &SignatureHelpData) documentation() ?arc.Arc[Markdown] {
 if data.documentation_handles.len == 0 { return none }
 return data.documentation_handles[0].clone()
}
pub fn (data &ParameterInfo) documentation() ?arc.Arc[Markdown] {
 if data.documentation_handles.len == 0 { return none }
 return data.documentation_handles[0].clone()
}
pub fn (data &Markdown) registry() ?arc.Arc[LanguageRegistry] {
 if data.registry_owner.values.len == 0 { return none }
 return data.registry_owner.values[0].clone()
}
