module acpelicitation


pub struct ElicitationRequest {
pub:
	request V2Request
	// v2 removed `pattern`, but Zed still validates it for v1 forms.
	v1_string_patterns map[string]string
}

pub fn from_v2(request V2Request) ElicitationRequest {
	return ElicitationRequest{request: request}
}

pub fn request_from_v1(request V1Request) !ElicitationRequest {
	return request_from_v1_borrowed(&request)!
}

fn request_from_v1_borrowed(request &V1Request) !ElicitationRequest {
	mut patterns := map[string]string{}
	mode := &request.mode
	converted := match mode {
		V1FormMode {
			V2Mode(V2FormMode{
				scope: scope_from_v1_borrowed(&mode.scope)!
				requested_schema: schema_from_v1_borrowed(&mode.requested_schema, mut patterns)!
			})
		}
		UrlMode {
			V2Mode(UrlMode{scope: scope_from_v1_borrowed(&mode.scope)!, elicitation_id: mode.elicitation_id.clone(), url: mode.url.clone()})
		}
		OtherMode {
			V2Mode(OtherMode{mode: mode.mode.clone(), scope: scope_from_v1_borrowed(&mode.scope)!, fields: mode.fields.clone()})
		}
		Unsupported { return error('unsupported v1 elicitation mode') }
	}
	return ElicitationRequest{
		request: V2Request{mode: converted, message: request.message.clone(), meta: request.meta}
		v1_string_patterns: patterns
	}
}

pub fn response_to_v1(response V2Response) !V1Response {
	return response_to_v1_borrowed(&response)!
}

fn response_to_v1_borrowed(response &V2Response) !V1Response {
	action := &response.action
	converted := match action {
		AcceptAction {
			mut content := ?map[string]ContentValue(none)
			if original := action.content {
				mut values := map[string]ContentValue{}
				mut names := original.keys()
				names.sort()
				for name in names {
					value := original[name] or { panic('missing elicitation response entry') }
					values[name] = content_value_to_v1_borrowed(&value)!
				}
				content = values
			}
			Action(AcceptAction{content: content})
		}
		DeclineAction { Action(DeclineAction{}) }
		CancelAction { Action(CancelAction{}) }
		OtherAction { Action(OtherAction{action: action.action.clone(), fields: action.fields.clone()}) }
		Unsupported { return error('unsupported v2 elicitation action') }
	}
	return V1Response{action: converted, meta: response.meta}
}

pub fn scope_from_v1(scope Scope) !Scope {
	return scope_from_v1_borrowed(&scope)!
}

fn scope_from_v1_borrowed(scope &Scope) !Scope {
	return match scope {
		SessionScope { Scope(SessionScope{session_id: scope.session_id.clone(), tool_call_id: clone_tool_call_id(scope)}) }
		RequestScope { Scope(RequestScope{request_id: request_id_from_v1_borrowed(&scope.request_id)!}) }
		Unsupported { return error('unsupported v1 elicitation scope') }
	}
}

pub fn request_id_from_v1(id RequestId) !RequestId {
	return request_id_from_v1_borrowed(&id)!
}

fn request_id_from_v1_borrowed(id &RequestId) !RequestId {
	return match id {
		RequestNumber { RequestId(RequestNumber{value: id.value}) }
		RequestString { RequestId(RequestString{value: id.value.clone()}) }
		NullRequestId { return error('elicitation cannot be scoped to a null request ID') }
	}
}

pub fn schema_from_v1(schema V1Schema, mut patterns map[string]string) !V2Schema {
	return schema_from_v1_borrowed(&schema, mut patterns)!
}

fn schema_from_v1_borrowed(schema &V1Schema, mut patterns map[string]string) !V2Schema {
	if schema.type_ != .object {
		return error('unsupported v1 elicitation schema type')
	}
	mut properties := map[string]V2Property{}
	mut names := schema.properties.keys()
	names.sort()
	for name in names {
		property := schema.properties[name] or { panic('missing elicitation schema entry') }
		if property is V1StringProperty {
			if pattern := property.pattern {
				patterns[name] = pattern.clone()
			}
		}
		properties[name] = property_from_v1_borrowed(&property)!
	}
	return V2Schema{
		type_: .object
		title: schema.title
		properties: properties
		required: schema.required
		description: schema.description
		meta: schema.meta
	}
}

pub fn property_from_v1(property V1Property) !V2Property {
	return property_from_v1_borrowed(&property)!
}

fn property_from_v1_borrowed(property &V1Property) !V2Property {
	return match property {
		V1StringProperty {
			mut format := ?StringFormat(none)
			if old := property.format { format = string_format_from_v1(old)! }
			mut options := ?[]EnumOption(none)
			if old := property.one_of {
				mut values := []EnumOption{}
				for option in old { values << enum_option_from_v1(option) }
				options = values
			}
			V2Property(StringProperty{
				title: property.title
				description: property.description
				min_length: property.min_length
				max_length: property.max_length
				format: format
				default_value: property.default_value
				enum_values: property.enum_values
				one_of: options
				meta: property.meta
			})
		}
		NumberProperty {
			V2Property(NumberProperty{title: property.title, description: property.description,
				minimum: property.minimum, maximum: property.maximum, default_value: property.default_value, meta: property.meta})
		}
		IntegerProperty {
			V2Property(IntegerProperty{title: property.title, description: property.description,
				minimum: property.minimum, maximum: property.maximum, default_value: property.default_value, meta: property.meta})
		}
		BooleanProperty {
			V2Property(BooleanProperty{title: property.title, description: property.description, default_value: property.default_value, meta: property.meta})
		}
		ArrayProperty {
			V2Property(ArrayProperty{title: property.title, description: property.description,
				min_items: property.min_items, max_items: property.max_items, items: items_from_v1_borrowed(&property.items)!,
				default_value: property.default_value, meta: property.meta})
		}
		OtherProperty { V2Property(OtherProperty{type_name: property.type_name.clone(), fields: property.fields.clone()}) }
		Unsupported { return error('unsupported v1 elicitation property schema') }
	}
}

pub fn string_format_from_v1(format StringFormat) !StringFormat {
	return match format {
		.email { StringFormat.email }
		.uri { StringFormat.uri }
		.date { StringFormat.date }
		.date_time { StringFormat.date_time }
		.unsupported { return error('unsupported v1 elicitation string format') }
	}
}

pub fn enum_option_from_v1(option EnumOption) EnumOption {
	return option.clone()
}

pub fn items_from_v1(items Items) !Items {
	return items_from_v1_borrowed(&items)!
}

fn items_from_v1_borrowed(items &Items) !Items {
	return match items {
		StringItems { Items(StringItems{values: items.values.clone(), meta: items.meta}) }
		TitledItems {
			mut options := []EnumOption{}
			for option in items.options { options << enum_option_from_v1(option) }
			Items(TitledItems{options: options, meta: items.meta})
		}
		OtherItems { Items(OtherItems{type_name: items.type_name.clone(), fields: items.fields.clone()}) }
		Unsupported { return error('unsupported v1 elicitation multi-select items') }
	}
}

pub fn content_value_to_v1(value ContentValue) !ContentValue {
	return content_value_to_v1_borrowed(&value)!
}

fn content_value_to_v1_borrowed(value &ContentValue) !ContentValue {
	return match value {
		StringContent { ContentValue(StringContent{value: value.value.clone()}) }
		IntegerContent { ContentValue(IntegerContent{value: value.value}) }
		NumberContent { ContentValue(NumberContent{value: value.value}) }
		BooleanContent { ContentValue(BooleanContent{value: value.value}) }
		StringArrayContent { ContentValue(StringArrayContent{value: value.value.clone()}) }
		Unsupported { return error('unsupported v2 elicitation content value') }
	}
}

// Return an independent shared owner, never an alias of an Option payload.
pub fn clone_tool_call_id(scope &SessionScope) OptionalSharedId {
	return scope.tool_call_id.clone()
}
