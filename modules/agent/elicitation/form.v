// SPDX-License-Identifier: GPL-3.0-or-later
module elicitation

import sync.arc

pub fn new_form(schema &ElicitationSchema, factory &EditorFactory, validator &PatternValidator) !ElicitationFormState {
	return with_v1_string_patterns(schema, map[string]string{}, factory, validator)
}

pub fn with_v1_string_patterns(schema &ElicitationSchema, patterns map[string]string, factory &EditorFactory,
	validator &PatternValidator) !ElicitationFormState {
	$if !ownership ? {
		$compile_error('elicitation requires V -ownership')
	}
	mut fields := []FieldState{}
	for i in 0 .. schema.properties.len {
		property := &schema.properties[i]
		item := &property.schema
		// The store rejects required properties that cannot be rendered. The
		// remaining unsupported properties are optional and omitted from the form.
		if !item.renderable || item.kind == .unknown { continue }
		required := property.name in schema.required
		title := property_title(&property.name, item)
		mut field := FieldState{ name: property.name.clone() }
		match item.kind {
			.string {
				options := single_select_options(item)
				if options.len == 0 {
					mut initial := ''
					if value := item.string_default {
						pattern := if property.name in patterns {
							?string(patterns[property.name].clone())
						} else {
							?string(none)
						}
						mut valid := true
						validate_string_value(&title, item, pattern, &value, validator) or { valid = false }
						if valid { initial = value.clone() }
					}
					field.editors << new_text_editor(factory, &initial)!
				} else {
					field = FieldState{ name: property.name.clone(), kind: .single_select }
					if value := single_select_default_value(item, &options) {
						field.selected = value
					} else if required {
						field.selected = options[0].value.clone()
					}
				}
			}
			.number {
				mut initial := ''
				if value := item.number_default {
					text := number_text(value)
					if _ := validate_number_value(&title, item, &text) { initial = text.clone() }
				}
				field.editors << new_text_editor(factory, &initial)!
			}
			.integer {
				mut initial := ''
				if value := item.integer_default {
					text := value.str()
					if _ := validate_integer_value(&title, item, &text) { initial = text.clone() }
				}
				field.editors << new_text_editor(factory, &initial)!
			}
			.boolean {
				field = FieldState{ name: property.name.clone(), kind: .boolean, boolean: item.boolean_default or { false } }
			}
			.array {
				field = FieldState{ name: property.name.clone(), kind: .multi_select }
				if values := multi_select_default_value(item) {
					for value in values {
						if value !in field.values { field.values << value.clone() }
					}
				}
			}
			.unknown { continue }
		}
		fields << field
	}
	return ElicitationFormState{ fields: fields, patterns: arc.new(PatternMap{ values: patterns }) }
}

pub fn (state &ElicitationFormState) snapshot() ElicitationFormSubmission {
	mut fields := []FieldValue{}
	for i in 0 .. state.fields.len {
		field := &state.fields[i]
		mut text := ''
		if field.editors.len > 0 { text = field.editors[0].text() }
		selected := if value := field.selected { ?string(value.clone()) } else { ?string(none) }
		fields << FieldValue{
			name:     field.name.clone()
			kind:     field.kind
			text:     text
			boolean:  field.boolean
			selected: selected
			values:   field.values.clone()
		}
	}
	return ElicitationFormSubmission{ fields: fields, patterns: state.patterns.clone() }
}

// The original card borrows the form until render consumes it. The current V
// checker does not retain a loan stored in a returned aggregate, so a retained
// card owns this equivalent snapshot. Immutable field values are copied, while
// editor entities retain shared identity and therefore still observe live text.
fn clone_form_state(state &ElicitationFormState) ElicitationFormState {
	mut fields := []FieldState{}
	for i in 0 .. state.fields.len {
		field := &state.fields[i]
		mut editors := []TextEditor{}
		for j in 0 .. field.editors.len { editors << field.editors[j].clone() }
		selected := if value := field.selected { ?string(value.clone()) } else { ?string(none) }
		fields << FieldState{
			name:     field.name.clone()
			kind:     field.kind
			editors:  editors
			boolean:  field.boolean
			selected: selected
			values:   field.values.clone()
		}
	}
	return ElicitationFormState{
		fields:        fields
		field_errors:  state.field_errors.clone()
		is_submitting: state.is_submitting
		patterns:      state.patterns.clone()
	}
}

pub fn (mut state ElicitationFormState) begin_submission() ?ElicitationFormSubmission {
	if state.is_submitting { return none }
	state.is_submitting = true
	return state.snapshot()
}

pub fn (mut state ElicitationFormState) validation_matches_current_values(submission &ElicitationFormSubmission) bool {
	current := state.snapshot()
	is_current := current.equals(submission)
	if !is_current { state.is_submitting = false }
	return is_current
}

pub fn (submission &ElicitationFormSubmission) equals(other &ElicitationFormSubmission) bool {
	if submission.fields.len != other.fields.len { return false }
	left := submission.patterns.get()
	right := other.patterns.get()
	if left.values.len != right.values.len { return false }
	for name, value in left.values {
		if name !in right.values || right.values[name] != value { return false }
	}
	for field in submission.fields {
		mut found := false
		for candidate in other.fields {
			if field.name != candidate.name { continue }
			found = true
			if field.kind != candidate.kind || field.text != candidate.text || field.boolean != candidate.boolean || field.selected != candidate.selected {
				return false
			}
			if field.values.len != candidate.values.len { return false }
			for value in field.values { if value !in candidate.values { return false } }
		}
		if !found { return false }
	}
	return true
}

pub fn (mut state ElicitationFormState) set_errors(errors map[string]string) {
	state.field_errors = errors
	state.is_submitting = false
}

pub fn (mut state ElicitationFormState) set_field_error(name string, message string) {
	state.field_errors[name] = message
}

pub fn (state &ElicitationFormState) errors() map[string]string {
	return state.field_errors.clone()
}

pub fn (state &ElicitationFormState) field_count() int { return state.fields.len }

fn (state &ElicitationFormState) field_index(name &string) ?int {
	for i in 0 .. state.fields.len { if state.fields[i].name == *name { return i } }
	return none
}

pub fn (state &ElicitationFormState) editor(name &string) ?TextEditor {
	i := state.field_index(name) or { return none }
	if state.fields[i].editors.len > 0 { return state.fields[i].editors[0].clone() }
	return none
}

pub fn (mut state ElicitationFormState) set_boolean(name &string, value bool) {
	i := state.field_index(name) or { return }
	if state.fields[i].kind != .boolean { return }
	state.fields[i].boolean = value
	state.field_errors.delete(*name)
}

pub fn (mut state ElicitationFormState) set_single_select(name &string, value string) {
	i := state.field_index(name) or { return }
	if state.fields[i].kind != .single_select { return }
	state.fields[i].selected = value
	state.field_errors.delete(*name)
}

pub fn (mut state ElicitationFormState) set_multi_select(name &string, value string, selected bool) {
	i := state.field_index(name) or { return }
	if state.fields[i].kind != .multi_select { return }
	if selected {
		if value !in state.fields[i].values { state.fields[i].values << value.clone() }
	} else {
		for j in 0 .. state.fields[i].values.len {
			if state.fields[i].values[j] == value {
				state.fields[i].values.delete(j)
				break
			}
		}
	}
	state.field_errors.delete(*name)
}

struct FieldContent {
	include bool
	value   ContentValue
}

pub fn (submission &ElicitationFormSubmission) validate(schema &ElicitationSchema, validator &PatternValidator) ValidationResult {
	mut content := []ContentEntry{}
	mut errors := map[string]string{}
	for i in 0 .. schema.properties.len {
		property := &schema.properties[i]
		for j in 0 .. submission.fields.len {
			field := &submission.fields[j]
			if field.name != property.name { continue }
			patterns := submission.patterns.get()
			pattern := if property.name in patterns.values {
				?string(patterns.values[property.name].clone())
			} else {
				?string(none)
			}
			validated := validate_field(property, field, property.name in schema.required, pattern, validator) or {
				errors[property.name.clone()] = err.msg()
				break
			}
			if validated.include {
				content << ContentEntry{ name: property.name.clone(), value: validated.value.clone() }
			}
			break
		}
	}
	// Rust returns Err(errors), not partial successful content, if any field fails.
	if errors.len > 0 { return ValidationResult{ errors: errors } }
	return ValidationResult{ content: content }
}

fn validate_field(property &Property, field &FieldValue, required bool, pattern ?string, validator &PatternValidator) !FieldContent {
	schema := &property.schema
	title := property_title(&property.name, schema)
	if schema.kind == .string && field.kind == .text {
		if field.text.len == 0 {
			if required { return error('${title} is required') }
			return FieldContent{}
		}
		validate_string_value(&title, schema, pattern, &field.text, validator)!
		return FieldContent{true, ContentValue{ kind: .string, text: field.text.clone() }}
	}
	if schema.kind == .string && field.kind == .single_select {
		if value := field.selected {
			validate_single_select_value(&title, schema, &value)!
			validate_string_value(&title, schema, pattern, &value, validator)!
			return FieldContent{true, ContentValue{ kind: .string, text: value.clone() }}
		}
		if required { return error('${title} is required') }
		return FieldContent{}
	}
	if schema.kind in [.number, .integer] && field.kind == .text {
		return validate_numeric_field(&title, schema, &field.text, required)
	}
	if schema.kind == .boolean && field.kind == .boolean {
		if required || field.boolean || schema.boolean_default != none {
			return FieldContent{true, ContentValue{ kind: .boolean, boolean: field.boolean }}
		}
		return FieldContent{}
	}
	if schema.kind == .array && field.kind == .multi_select {
		mut values := []string{}
		options := multi_select_options(schema)
		for option in options { if option.value in field.values { values << option.value.clone() } }
		values.sort()
		if values.len == 0 && !required { return FieldContent{} }
		if minimum := schema.min_items {
			if u64(values.len) < minimum { return error('${title} needs more selections') }
		}
		if maximum := schema.max_items {
			if u64(values.len) > maximum { return error('${title} has too many selections') }
		}
		return FieldContent{true, ContentValue{ kind: .array, values: values }}
	}
	return FieldContent{}
}

// Keep the trimmed owning string in function scope. The pinned ownership
// compiler otherwise emits duplicate cleanup for a branch-local promoted value.
fn validate_numeric_field(title &string, schema &PropertySchema, text &string, required bool) !FieldContent {
	value := trim_unicode(text)
	if value.len == 0 {
		if required { return error('${*title} is required') }
		return FieldContent{}
	}
	if schema.kind == .number {
		parsed := validate_number_value(title, schema, &value)!
		return FieldContent{true, ContentValue{ kind: .number, number: parsed }}
	}
	parsed := validate_integer_value(title, schema, &value)!
	return FieldContent{true, ContentValue{ kind: .integer, integer: parsed }}
}
