module apicompatibleprovider

import modules.llm.apikeystate
import sync
import sync.arc
import unicode

pub struct Settings implements IClone {
pub:
	url string
	options map[string]string
}

pub fn (settings &'a Settings) api_url['a]() &'a string { return &settings.url }

struct NativeMutex implements Drop {
mut:
	value sync.Mutex
	initialized bool
}
fn (mut mutex NativeMutex) drop() { if mutex.initialized { mutex.value.destroy(); mutex.initialized = false } }

struct ProviderData[S] {
	id arc.Arc[string]
	keys apikeystate.ApiKeyState
	credentials arc.Arc[apikeystate.CredentialsProvider]
mut:
	mutex NativeMutex
	settings S
	notifications u64
}

pub struct ProviderState[S] implements IClone {
	data arc.Arc[ProviderData[S]]
}

pub fn (state &ProviderState[S]) clone() ProviderState[S] { return ProviderState[S]{data: state.data.clone()} }

pub struct SettingsObserver[S] {
	target arc.Weak[ProviderData[S]]
}

// The application retains detached subscriptions and executes detached store
// tasks. All native work remains explicit; no credentials backend is invented.
pub interface Runtime[S] {
mut:
	resolve_settings(id &string) ?S
	environment(name &string) ?string
	observe_settings(observer SettingsObserver[S])
	observe_state(state ProviderState[S])
	notify()
	detach_store(task apikeystate.StoreTask)
	remove_from_settings(id &string)
	authentication_result(keys &apikeystate.ApiKeyState) !
	log_error(message string)
}

pub fn environment_name(id &string) string {
	chars := ('${*id}_API_KEY').runes()
	mut result := ''.to_owned()
	for i, ch in chars {
		if ch == `_` || ch == `-` || unicode.is_space(ch) {
			if result.len > 0 && !result.ends_with('_') { result += '_' }
			continue
		}
		if i > 0 && result.len > 0 && !result.ends_with('_') {
			previous := chars[i - 1]
			next_lower := i + 1 < chars.len && unicode.is_lower(chars[i + 1])
			boundary := (unicode.is_lower(previous) && unicode.is_upper(ch))
				|| (unicode.is_upper(previous) && unicode.is_upper(ch) && next_lower)
				|| (unicode.is_digit(previous) && unicode.is_letter(ch))
				|| (unicode.is_letter(previous) && unicode.is_digit(ch))
			if boundary { result += '_' }
		}
		result += unicode.to_upper(ch).str()
	}
	return result.trim('_')
}

pub fn new_state[S](id arc.Arc[string], credentials arc.Arc[apikeystate.CredentialsProvider],
	mut runtime Runtime[S]) ProviderState[S] {
	env_name := environment_name(id.get())
	settings := runtime.resolve_settings(id.get()) or { S{} }
	url := settings.api_url().clone()
	keys := apikeystate.new(url, apikeystate.EnvVar{name: env_name.clone(), value: runtime.environment(&env_name)})
	data := arc.new(ProviderData[S]{id: id, keys: keys, settings: settings, credentials: credentials})
	{
		mut inner := unsafe { data.get() }
		inner.mutex.value.init()
		inner.mutex.initialized = true
	}
	runtime.observe_settings(SettingsObserver[S]{target: data.downgrade()})
	return ProviderState[S]{data: data}
}

pub fn (observer &SettingsObserver[S]) changed(mut runtime Runtime[S]) {
	owner := observer.target.upgrade() or { return }
	settings := runtime.resolve_settings(owner.get().id.get()) or { return }
	state := ProviderState[S]{data: owner}
	state.update_settings(settings, mut runtime)
}

pub fn (state &ProviderState[S]) id() string { return state.data.get().id.get().clone() }

pub fn (state &ProviderState[S]) settings() S {
	mut data := unsafe { state.data.get() }
	data.mutex.value.lock()
	defer { data.mutex.value.unlock() }
	return data.settings.clone()
}

pub fn (state &ProviderState[S]) is_authenticated() bool { return state.data.get().keys.has_key() }

pub fn (state &ProviderState[S]) set_api_key(key ?string) !apikeystate.StoreTask {
	settings := state.settings()
	return state.data.get().keys.store(settings.api_url().clone(), key, state.data.get().credentials.clone())!
}

pub fn (state &ProviderState[S]) authenticate() apikeystate.Completion {
	settings := state.settings()
	return state.data.get().keys.load_if_needed(settings.api_url().clone(), state.data.get().credentials.clone())
}

pub fn (state &ProviderState[S]) update_settings(settings S, mut runtime Runtime[S]) {
	mut data := unsafe { state.data.get() }
	data.mutex.value.lock()
	if data.settings == settings { data.mutex.value.unlock(); return }
	data.keys.handle_url_change(settings.api_url().clone(), data.credentials.clone())
	data.settings = settings
	data.notifications++
	data.mutex.value.unlock()
	runtime.notify()
}

pub struct ConfigurationView[S] {
	state ProviderState[S]
	provider_name string
	placeholder string
mut:
	editor_text string
	load_credentials_task []apikeystate.Completion
}

pub fn new_configuration_view[S](state ProviderState[S], provider_name string, placeholder string,
	mut runtime Runtime[S]) ConfigurationView[S] {
	runtime.observe_state(state.clone())
	load := state.authenticate()
	return ConfigurationView[S]{state: state, provider_name: provider_name, placeholder: placeholder,
		load_credentials_task: [load]}
}

pub fn (mut view ConfigurationView[S]) set_editor_text(text string) { view.editor_text = text }

// Drive the source's loading task once the native credential host is polled.
pub fn (mut view ConfigurationView[S]) poll_loading(mut host apikeystate.CredentialsHost,
	mut runtime Runtime[S]) {
	if view.load_credentials_task.len == 0 { return }
	view.state.data.get().keys.poll(mut host)
	if !view.load_credentials_task[0].is_ready() { return }
	runtime.authentication_result(&view.state.data.get().keys) or {
		if err !is apikeystate.AuthenticateError || !(err as apikeystate.AuthenticateError).credentials_not_found {
			runtime.log_error('Failed to load ${view.provider_name}-compatible provider API credentials: ${err}')
		}
	}
	view.load_credentials_task.clear()
	runtime.notify()
}

pub fn (mut view ConfigurationView[S]) save_api_key(mut runtime Runtime[S]) ! {
	key := view.editor_text.trim_space()
	if key.len == 0 { return }
	// url changes can cause the editor to be displayed again
	view.editor_text = ''.to_owned()
	runtime.detach_store(view.state.set_api_key(key)!)
}

pub fn (mut view ConfigurationView[S]) reset_api_key(mut runtime Runtime[S]) ! {
	view.editor_text = ''.to_owned()
	runtime.detach_store(view.state.set_api_key(none)!)
}

pub fn (mut view ConfigurationView[S]) remove_provider(mut runtime Runtime[S]) {
	id := view.state.id()
	runtime.remove_from_settings(&id)
}

pub fn (view &ConfigurationView[S]) should_render_editor() bool { return !view.state.is_authenticated() }

pub enum Action { none confirm reset remove }

pub struct Element implements IClone {
pub:
	kind string
	id string
	text string
	style map[string]string
	action Action
	children []Element
}

fn label(text string) Element { return Element{kind: 'label', text: text} }

pub fn (view &ConfigurationView[S]) render() Element {
	if view.load_credentials_task.len > 0 {
		return Element{kind: 'div', children: [label('Loading credentials…')]}
	}
	keys := &view.state.data.get().keys
	env_set := keys.is_from_env_var()
	env_name := keys.env_var_name()
	settings := view.state.settings()
	section := if view.should_render_editor() {
		Element{kind: 'v_flex', action: .confirm, children: [
			label("To use Zed's agent with an ${view.provider_name}-compatible provider, you need to add an API key."),
			Element{kind: 'div', style: {'padding_top': 'Base04.rems'}, children: [
				Element{kind: 'input', text: view.editor_text.clone(), style: {'placeholder': view.placeholder.clone()}}]},
			Element{kind: 'label', text: 'You can also set the ${env_name} environment variable and restart Zed.',
				style: {'size': 'small', 'color': 'muted'}}]}
	} else {
		message := if env_set { 'API key set in ${env_name} environment variable' }
			else { 'API key configured for ${*settings.api_url()}' }
		tooltip := if env_set { 'To reset your API key, unset the ${env_name} environment variable.' } else { '' }
		Element{kind: 'h_flex', style: {'margin_top': '1', 'padding': '1', 'justify': 'between',
			'rounded': 'md', 'border': '1', 'border_color': 'theme.border', 'background': 'theme.background'}, children: [
			Element{kind: 'h_flex', style: {'flex': '1', 'min_width': '0', 'gap': '1'}, children: [
				Element{kind: 'icon', text: 'Check', style: {'color': 'success'}},
				Element{kind: 'div', style: {'width': 'full', 'overflow_x': 'hidden', 'text_overflow': 'ellipsis'}, children: [label(message)]}]},
			Element{kind: 'h_flex', style: {'flex_shrink': '0'}, children: [
				Element{kind: 'button', id: 'reset-api-key', text: 'Reset API Key', action: .reset,
					style: {'label_size': 'small', 'start_icon': 'Undo', 'icon_size': 'small', 'layer': 'modal_surface', 'tooltip': tooltip}}]}]}
	}
	return Element{kind: 'v_flex', style: {'size': 'full', 'gap': '4'}, children: [section,
		Element{kind: 'h_flex', style: {'width': 'full', 'justify': 'end'}, children: [
			Element{kind: 'button', id: 'remove-compatible-provider', text: 'Remove Provider', action: .remove,
				style: {'style': 'outlined_ghost', 'label_size': 'small', 'start_icon': 'Trash', 'icon_size': 'small', 'icon_color': 'muted'}}]}]}
}

pub fn (mut view ConfigurationView[S]) dispatch(action Action, mut runtime Runtime[S]) ! {
	match action {
		.none {}
		.confirm { view.save_api_key(mut runtime)! }
		.reset { view.reset_api_key(mut runtime)! }
		.remove { view.remove_provider(mut runtime) }
	}
}

// Exact mutation performed by the source's settings update closure. The host
// supplies absent sections as none and persists the resulting maps atomically.
pub fn remove_provider_entries(id &string, mut openai map[string]Settings,
	mut anthropic map[string]Settings) {
	openai.delete(*id)
	anthropic.delete(*id)
}
