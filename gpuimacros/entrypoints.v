module gpuimacros

pub fn derive_action(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .derive_action, TokenStream{}, input)
}

pub fn register_action(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .register_action, TokenStream{}, input)
}

pub fn derive_into_element(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .derive_into_element, TokenStream{}, input)
}

pub fn derive_render(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .derive_render, TokenStream{}, input)
}

pub fn derive_app_context(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .derive_app_context, TokenStream{}, input)
}

pub fn derive_visual_context(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .derive_visual_context, TokenStream{}, input)
}

pub fn style_helpers(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .style_helpers, TokenStream{}, input)
}

pub fn visibility_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .visibility_style_methods, TokenStream{}, input)
}

pub fn margin_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .margin_style_methods, TokenStream{}, input)
}

pub fn padding_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .padding_style_methods, TokenStream{}, input)
}

pub fn position_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .position_style_methods, TokenStream{}, input)
}

pub fn overflow_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .overflow_style_methods, TokenStream{}, input)
}

pub fn cursor_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .cursor_style_methods, TokenStream{}, input)
}

pub fn border_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .border_style_methods, TokenStream{}, input)
}

pub fn box_shadow_style_methods(macros &Macros, input TokenStream) TokenStream {
	return dispatch(macros, .box_shadow_style_methods, TokenStream{}, input)
}

pub fn test(macros &Macros, arguments TokenStream, input TokenStream) TokenStream {
	return dispatch(macros, .test, arguments, input)
}

pub fn bench(macros &Macros, arguments TokenStream, input TokenStream) TokenStream {
	return dispatch(macros, .bench, arguments, input)
}

pub fn property_test(macros &Macros, arguments TokenStream, input TokenStream) TokenStream {
	return dispatch(macros, .property_test, arguments, input)
}

pub fn derive_inspector_reflection(macros &Macros, arguments TokenStream, input TokenStream) TokenStream {
	return dispatch(macros, .derive_inspector_reflection, arguments, input)
}
