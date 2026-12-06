module agenttemplates

import sync.arc

// Dev builds read the checkout's templates at runtime instead of embedding
// them; see the `assets` crate for the rationale.
// Assets carries the fs_embed selection to the host's real asset loader.

pub struct Templates {
pub:
	engine Handlebars
}

pub fn new_templates(host &Host) arc.Arc[Templates] {
	engine := host.new_handlebars() or { panic(err.msg()) }
	engine.set_strict_mode(engine.id, true) or { panic(err.msg()) }
	name := 'contains'
	engine.register_helper(engine.id, &name, contains) or { panic(err.msg()) }
	assets := Assets{}
	engine.register_embed_templates(engine.id, &assets) or { panic(err.msg()) }
	return arc.new(Templates{engine: engine})
}

// TemplateInput is the associated template name plus a Serde-compatible value.
// Other source templates can supply this boundary without changing rendering.
pub struct TemplateInput implements IClone {
pub:
	template_name string
	value Value
}

pub fn render_template(template &TemplateInput, templates &Templates) !string {
	return templates.engine.render(templates.engine.id, &template.template_name, &template.value)!
}

pub struct SystemPromptTemplate['a] {
pub:
	project &'a ProjectContext
	available_tools []string
	model_name ?string
	date string
	/// Contents of the user-global `~/.config/zed/AGENTS.md` file (or the
	/// platform equivalent), if present and non-empty.
	user_agents_md ?string
	/// Whether agent-run terminal commands are wrapped in an OS-level
	/// sandbox for this thread. When `true` — and the `terminal` tool is
	/// in `available_tools` — the rendered prompt describes the sandbox's
	/// read/write/network rules and the per-command flags the model can
	/// request to relax them. Otherwise the prompt omits the sandbox
	/// section entirely.
	sandboxing bool
	/// Whether the host is Linux. The writable-temp story differs by
	/// platform (Linux exposes an ephemeral `tmpfs` over `/tmp`; other
	/// platforms provide a persistent per-thread `$TMPDIR`), so the sandbox
	/// section describes the right one rather than advertising a `$TMPDIR`
	/// that doesn't behave as stated.
	is_linux bool
	/// Whether the host is Windows.
	is_windows bool
	/// The shell terminal commands run in.
	shell string
}

pub fn (template &SystemPromptTemplate['a]) as_template['a]() TemplateInput {
	mut fields := map[string]Value{}
	for key, value in template.project.serialized_fields {
		fields[key] = value.clone()
	}
	mut tools := []Value{}
	for tool in template.available_tools {
		tools << Value{kind: .text, text: tool.clone()}
	}
	fields['available_tools'] = Value{kind: .array, array: tools}
	fields['model_name'] = if value := template.model_name {
		Value{kind: .text, text: value.clone()}
	} else { Value{} }
	fields['date'] = Value{kind: .text, text: template.date.clone()}
	fields['user_agents_md'] = if value := template.user_agents_md {
		Value{kind: .text, text: value.clone()}
	} else { Value{} }
	fields['sandboxing'] = Value{kind: .boolean, boolean: template.sandboxing}
	fields['is_linux'] = Value{kind: .boolean, boolean: template.is_linux}
	fields['is_windows'] = Value{kind: .boolean, boolean: template.is_windows}
	fields['shell'] = Value{kind: .text, text: template.shell.clone()}
	return TemplateInput{
		template_name: 'system_prompt.hbs'.to_owned()
		value: Value{kind: .object, object: fields}
	}
}

pub fn (template &SystemPromptTemplate['a]) render['a](templates &Templates) !string {
	input := template.as_template()
	return render_template(&input, templates)!
}

/// Handlebars helper for checking if an item is in a list
pub fn contains(helper &Helper, mut output Output) ! {
	if helper.parameters.len == 0 || helper.parameters[0].kind != .array {
		return error('contains: missing or invalid list parameter')
	}
	if helper.parameters.len < 2 {
		return error('contains: missing or invalid query parameter')
	}
	list := &helper.parameters[0].array
	query := &helper.parameters[1]
	for item in *list {
		if item.equals(query) {
			text := 'true'
			output.write(&text)!
			break
		}
	}
}
