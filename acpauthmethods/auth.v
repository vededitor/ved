// Zed crates/acp_thread/src/auth_methods.rs @ 1ee5d079e0c70319134f3579db345be210b808bb.
module acpauthmethods

pub enum AuthKind { agent terminal unsupported }

// Metadata is an owned JSON fragment. The ACP codec is a sibling boundary.
pub struct LegacyMethod {
pub:
	kind AuthKind
	id string
	name string
	description ?string
	meta ?string
	args ?[]string
	env ?map[string]string
}
pub struct EnvVariable {
pub:
	name string
	value string
}
pub struct AuthMethod {
pub:
	kind AuthKind
	method_id string
	name string
	description ?string
	meta ?string
	args ?[]string
	env ?[]EnvVariable
}
fn compare_env(a &EnvVariable, b &EnvVariable) int {
	if a.name < b.name { return -1 }
	if a.name > b.name { return 1 }
	return 0
}
pub fn from_v1(methods []LegacyMethod) ![]AuthMethod {
	mut converted := []AuthMethod{cap: methods.len}
	for i in 0 .. methods.len {
		method := &methods[i]
		if method.kind == .unsupported { return error('Unsupported legacy authentication method') }
		mut env := ?[]EnvVariable(none)
		mut args := ?[]string(none)
		if method.kind == .terminal {
			if variables := method.env {
				mut sorted := []EnvVariable{cap: variables.len}
				for name, value in variables {
					sorted << EnvVariable{name: name.clone(), value: value.clone()}
				}
				sorted.sort_with_compare(compare_env)
				env = sorted
			}
			if values := method.args { args = values.clone() }
		}
		mut desc := ?string(none)
		mut metadata := ?string(none)
		if d := method.description { desc = d.clone() }
		if m := method.meta { metadata = m.clone() }
		converted << AuthMethod{kind: method.kind, method_id: method.id.clone(), name: method.name.clone(), description: desc, meta: metadata, args: args, env: env}
	}
	return converted
}
pub fn is_supported(method &AuthMethod) bool { return method.kind == .agent || method.kind == .terminal }
