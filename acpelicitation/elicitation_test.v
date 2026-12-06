module acpelicitation

import sync.arc

fn metadata(text string) ?JsonValue {
	return JsonValue{encoded: text}
}

fn request_scope(number i64) Scope {
	return Scope(RequestScope{request_id: RequestNumber{value: number}})
}

fn test_v2_passthrough_keeps_shared_identity_and_empty_patterns() {
	id := arc.new('elicitation'.to_owned())
	request := V2Request{
		mode: UrlMode{scope: request_scope(0), elicitation_id: id.clone(), url: 'https://example.com'.to_owned()}
		message: 'message'.to_owned()
		meta: metadata('{"nested":[null,true]}')
	}
	converted := from_v2(request)
	assert converted.v1_string_patterns.len == 0
	assert converted.request.message == 'message'
	assert (converted.request.meta or { panic('missing metadata') }).encoded == '{"nested":[null,true]}'
	mode := converted.request.mode
	if mode is UrlMode {
		assert arc.ptr_eq(&id, &mode.elicitation_id)
		assert mode.url == 'https://example.com'
	} else { assert false }
}

fn session_lifetime() arc.Weak[string] {
	id := arc.new('session/ \x00 雪 😀'.to_owned())
	tool := arc.new('tool'.to_owned())
	weak := id.downgrade()
	converted := scope_from_v1(SessionScope{session_id: id.clone(), tool_call_id: some_id(tool.clone())}) or { panic(err) }
	if converted is SessionScope {
		assert arc.ptr_eq(&id, &converted.session_id)
		tool_id := converted.tool_call_id.get()
		assert arc.ptr_eq(&tool, &tool_id)
		assert *converted.session_id.get() == 'session/ \x00 雪 😀'
	} else { assert false }
	return weak
}

fn test_session_ids_keep_arc_backing_and_release_on_scope_exit() {
	weak := session_lifetime()
	if owner := weak.upgrade() {
		_ = owner
		assert false, 'converted scope leaked a strong ID owner'
	}
}

fn test_request_ids_preserve_integer_precision_and_string_identity() {
	numeric := request_id_from_v1(RequestNumber{value: i64(9007199254740993)}) or { panic(err) }
	if numeric is RequestNumber { assert numeric.value == i64(9007199254740993) } else { assert false }
	id := arc.new('0001'.to_owned())
	converted := request_id_from_v1(RequestString{value: id.clone()}) or { panic(err) }
	if converted is RequestString {
		assert arc.ptr_eq(&id, &converted.value)
		assert *converted.value.get() == '0001'
	} else { assert false }
	if _ := request_id_from_v1(NullRequestId{}) { assert false } else {
		assert err.msg() == 'elicitation cannot be scoped to a null request ID'
	}
}

fn test_form_schema_preserves_every_property_field_and_extracts_patterns() {
	mut properties := map[string]V1Property{}
	properties['name'] = V1StringProperty{
		title: 'Name'.to_owned(), description: 'Display name'.to_owned(), min_length: u64(1), max_length: u64(64)
		pattern: '^[a-z]+$'.to_owned(), format: .email, default_value: 'ada'.to_owned()
		enum_values: ['ada'.to_owned(), 'grace'.to_owned()]
		one_of: [EnumOption{value: 'grace'.to_owned(), title: 'Grace'.to_owned(), description: 'Second'.to_owned(), meta: metadata('{"option":[2,1]}')}]
		meta: metadata('{"nested":true}')
	}
	properties['rating'] = NumberProperty{title: 'Rating'.to_owned(), description: 'Score'.to_owned(), minimum: -1.5, maximum: 9.5, default_value: 2.5, meta: metadata('{}')}
	properties['count'] = IntegerProperty{title: 'Count'.to_owned(), description: 'Quantity'.to_owned(), minimum: i64(-4), maximum: i64(9007199254740993), default_value: i64(3), meta: metadata('{"integer":null}')}
	properties['enabled'] = BooleanProperty{title: 'Enabled'.to_owned(), description: 'Toggle'.to_owned(), default_value: false, meta: metadata('{"boolean":true}')}
	properties['unknown'] = OtherProperty{type_name: '_location'.to_owned(), fields: {'nested': JsonValue{encoded: '{"precision":[1,null,"city"]}'.to_owned()}}}
	request := V1Request{
		mode: V1FormMode{scope: request_scope(0), requested_schema: V1Schema{
			title: 'Details'.to_owned(), description: 'Complete this form'.to_owned(), properties: properties
			required: ['unknown'.to_owned(), 'name'.to_owned(), 'name'.to_owned()], meta: metadata('{"schema":{}}')
		}}
		message: 'Provide details'.to_owned(), meta: metadata('{"request":[null,1,"value"]}')
	}
	converted := request_from_v1(request) or { panic(err) }
	assert converted.v1_string_patterns == {'name': '^[a-z]+$'}
	assert converted.request.message == 'Provide details'
	assert (converted.request.meta or { panic('request meta') }).encoded == '{"request":[null,1,"value"]}'
	mode := converted.request.mode
	if mode is V2FormMode {
		schema := mode.requested_schema
		assert schema.type_ == .object
		assert (schema.title or { '' }) == 'Details'
		assert (schema.description or { '' }) == 'Complete this form'
		assert (schema.required or { []string{} }) == ['unknown', 'name', 'name']
		assert (schema.meta or { panic('schema meta') }).encoded == '{"schema":{}}'
		name := schema.properties['name'] or { panic('name') }
		if name is StringProperty {
			assert (name.title or { '' }) == 'Name'
			assert (name.description or { '' }) == 'Display name'
			assert (name.min_length or { 0 }) == 1 && (name.max_length or { 0 }) == 64
			assert (name.format or { StringFormat.unsupported }) == .email
			assert (name.default_value or { '' }) == 'ada'
			assert (name.enum_values or { []string{} }) == ['ada', 'grace']
			options := name.one_of or { panic('oneOf') }
			assert options.len == 1 && options[0].value == 'grace' && options[0].title == 'Grace'
			assert (options[0].description or { '' }) == 'Second'
			assert (options[0].meta or { panic('option meta') }).encoded == '{"option":[2,1]}'
			assert (name.meta or { panic('property meta') }).encoded == '{"nested":true}'
		} else { assert false }
		rating := schema.properties['rating'] or { panic('rating') }
		if rating is NumberProperty {
			assert (rating.minimum or { 0.0 }) == -1.5 && (rating.maximum or { 0.0 }) == 9.5
			assert (rating.default_value or { 0.0 }) == 2.5
			assert (rating.title or { '' }) == 'Rating' && (rating.description or { '' }) == 'Score'
			assert (rating.meta or { panic('number meta') }).encoded == '{}'
		} else { assert false }
		count := schema.properties['count'] or { panic('count') }
		if count is IntegerProperty {
			assert (count.maximum or { i64(0) }) == i64(9007199254740993)
			assert (count.minimum or { i64(0) }) == -4 && (count.default_value or { i64(0) }) == 3
			assert (count.title or { '' }) == 'Count' && (count.description or { '' }) == 'Quantity'
			assert (count.meta or { panic('integer meta') }).encoded == '{"integer":null}'
		} else { assert false }
		enabled := schema.properties['enabled'] or { panic('enabled') }
		if enabled is BooleanProperty {
			assert !(enabled.default_value or { true })
			assert (enabled.title or { '' }) == 'Enabled' && (enabled.description or { '' }) == 'Toggle'
			assert (enabled.meta or { panic('boolean meta') }).encoded == '{"boolean":true}'
		} else { assert false }
		unknown := schema.properties['unknown'] or { panic('unknown') }
		if unknown is OtherProperty {
			assert unknown.type_name == '_location'
			assert (unknown.fields['nested'] or { panic('nested') }).encoded == '{"precision":[1,null,"city"]}'
		} else { assert false }
	} else { assert false }
}

fn test_string_formats_absence_and_empty_values_remain_distinct() {
	for format in [StringFormat.email, .uri, .date, .date_time] {
		assert string_format_from_v1(format) or { panic(err) } == format
	}
	if _ := string_format_from_v1(.unsupported) { assert false } else {
		assert err.msg() == 'unsupported v1 elicitation string format'
	}
	property := property_from_v1(V1StringProperty{enum_values: []string{}, one_of: []EnumOption{}, default_value: ''.to_owned()}) or { panic(err) }
	if property is StringProperty {
		assert (property.enum_values or { panic('empty enum disappeared') }).len == 0
		assert (property.one_of or { panic('empty oneOf disappeared') }).len == 0
		assert (property.default_value or { panic('empty default disappeared') }) == ''
		assert property.format == none && property.title == none
	} else { assert false }
}

fn test_array_item_variants_fields_and_order() {
	property := property_from_v1(ArrayProperty{
		title: 'Choices'.to_owned(), description: 'Pick several'.to_owned(), min_items: u64(1), max_items: u64(3)
		items: StringItems{values: ['b'.to_owned(), 'a'.to_owned(), 'c'.to_owned()], meta: metadata('{"items":[3,2,1]}')}
		default_value: ['b'.to_owned(), 'a'.to_owned()], meta: metadata('{}')
	}) or { panic(err) }
	if property is ArrayProperty {
		assert (property.title or { '' }) == 'Choices' && (property.description or { '' }) == 'Pick several'
		assert (property.min_items or { 0 }) == 1 && (property.max_items or { 0 }) == 3
		assert (property.default_value or { []string{} }) == ['b', 'a']
		assert (property.meta or { panic('array meta') }).encoded == '{}'
		items := property.items
		if items is StringItems {
			assert items.values == ['b', 'a', 'c']
			assert (items.meta or { panic('item meta') }).encoded == '{"items":[3,2,1]}'
		} else { assert false }
	} else { assert false }
	titled := items_from_v1(TitledItems{options: [EnumOption{value: 'b'.to_owned(), title: 'B'.to_owned()}, EnumOption{value: 'a'.to_owned(), title: 'A'.to_owned()}], meta: metadata('{}')}) or { panic(err) }
	if titled is TitledItems {
		assert titled.options.len == 2 && titled.options[0].value == 'b' && titled.options[1].value == 'a'
		assert (titled.meta or { panic('titled meta') }).encoded == '{}'
	} else { assert false }
	other := items_from_v1(OtherItems{type_name: '_token'.to_owned(), fields: {'nested': JsonValue{encoded: '{"anyOf":[{"const":"a"}]}'.to_owned()}}}) or { panic(err) }
	if other is OtherItems {
		assert other.type_name == '_token'
		assert (other.fields['nested'] or { panic('other item field') }).encoded == '{"anyOf":[{"const":"a"}]}'
	} else { assert false }
}

fn test_url_and_other_request_modes_preserve_scopes_ids_and_extensions() {
	id := arc.new('elicitation-01'.to_owned())
	url := request_from_v1(V1Request{mode: UrlMode{scope: request_scope(i64(9007199254740993)), elicitation_id: id.clone(), url: 'https://example.com/complete'.to_owned()}, message: 'Complete setup'.to_owned(), meta: metadata('{}')}) or { panic(err) }
	url_mode := url.request.mode
	if url_mode is UrlMode {
		assert arc.ptr_eq(&id, &url_mode.elicitation_id)
		assert url_mode.url == 'https://example.com/complete'
		scope := url_mode.scope
		if scope is RequestScope {
			number := scope.request_id
			if number is RequestNumber { assert number.value == i64(9007199254740993) } else { assert false }
		} else { assert false }
	} else { assert false }
	other := request_from_v1(V1Request{mode: OtherMode{mode: '_browser'.to_owned(), scope: request_scope(2), fields: {'target': JsonValue{encoded: '{"options":[null,true]}'.to_owned()}}}, message: 'Future request'.to_owned()}) or { panic(err) }
	other_mode := other.request.mode
	if other_mode is OtherMode {
		assert other_mode.mode == '_browser'
		assert (other_mode.fields['target'] or { panic('target') }).encoded == '{"options":[null,true]}'
	} else { assert false }
}

fn test_accept_response_preserves_all_content_types_and_metadata() {
	mut values := map[string]ContentValue{}
	values['name'] = StringContent{value: 'Ada'.to_owned()}
	values['count'] = IntegerContent{value: i64(9007199254740993)}
	values['score'] = NumberContent{value: 1.25}
	values['enabled'] = BooleanContent{value: false}
	values['choices'] = StringArrayContent{value: ['b'.to_owned(), 'a'.to_owned()]}
	values['empty'] = StringArrayContent{value: []string{}}
	response := response_to_v1(V2Response{action: AcceptAction{content: values}, meta: metadata('{"response":{"nested":[null,true]}}')}) or { panic(err) }
	assert (response.meta or { panic('response meta') }).encoded == '{"response":{"nested":[null,true]}}'
	action := response.action
	if action is AcceptAction {
		if content := action.content {
		assert content.len == 6
		for name, value in content {
			match value {
				StringContent { assert name == 'name' && value.value == 'Ada' }
				IntegerContent { assert name == 'count' && value.value == i64(9007199254740993) }
				NumberContent { assert name == 'score' && value.value == 1.25 }
				BooleanContent { assert name == 'enabled' && !value.value }
				StringArrayContent { assert (name == 'choices' && value.value == ['b', 'a']) || (name == 'empty' && value.value.len == 0) }
				Unsupported { assert false }
			}
		}
		} else { assert false }
	} else { assert false }
}

fn test_response_absent_empty_decline_cancel_and_other_actions() {
	absent := response_to_v1(V2Response{action: AcceptAction{}}) or { panic(err) }
	a := absent.action
	if a is AcceptAction { assert a.content == none } else { assert false }
	empty := response_to_v1(V2Response{action: AcceptAction{content: map[string]ContentValue{}}}) or { panic(err) }
	b := empty.action
	if b is AcceptAction { assert (b.content or { panic('empty lost') }).len == 0 } else { assert false }
	decline := response_to_v1(V2Response{action: DeclineAction{}, meta: metadata('{}')}) or { panic(err) }
	assert decline.action is DeclineAction
	assert (decline.meta or { panic('decline meta') }).encoded == '{}'
	cancel := response_to_v1(V2Response{action: CancelAction{}}) or { panic(err) }
	assert cancel.action is CancelAction && cancel.meta == none
	other := response_to_v1(V2Response{action: OtherAction{action: '_defer'.to_owned(), fields: {'reason': JsonValue{encoded: '[null,"later"]'.to_owned()}}}}) or { panic(err) }
	c := other.action
	if c is OtherAction { assert c.action == '_defer' && (c.fields['reason'] or { panic('reason') }).encoded == '[null,"later"]' } else { assert false }
}

fn test_future_variants_and_invalid_scope_schema_content_fail_explicitly() {
	if _ := request_from_v1(V1Request{mode: Unsupported{name: 'future'}}) { assert false } else { assert err.msg() == 'unsupported v1 elicitation mode' }
	if _ := scope_from_v1(Unsupported{}) { assert false } else { assert err.msg() == 'unsupported v1 elicitation scope' }
	mut patterns := map[string]string{}
	if _ := schema_from_v1(V1Schema{type_: .unsupported}, mut patterns) { assert false } else { assert err.msg() == 'unsupported v1 elicitation schema type' }
	if _ := property_from_v1(Unsupported{}) { assert false } else { assert err.msg() == 'unsupported v1 elicitation property schema' }
	if _ := property_from_v1(V1StringProperty{format: .unsupported}) { assert false } else { assert err.msg() == 'unsupported v1 elicitation string format' }
	if _ := items_from_v1(Unsupported{}) { assert false } else { assert err.msg() == 'unsupported v1 elicitation multi-select items' }
	if _ := content_value_to_v1(Unsupported{}) { assert false } else { assert err.msg() == 'unsupported v2 elicitation content value' }
	if _ := response_to_v1(V2Response{action: Unsupported{}}) { assert false } else { assert err.msg() == 'unsupported v2 elicitation action' }
}
