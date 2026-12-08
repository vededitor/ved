module codestralclient

import json2
import sync.arc

pub fn codestral_api_url(app &App) string { return if url := app.settings.api_url { url.clone() } else { codestral_api_url_default } }

pub fn codestral_api_key_state(mut app App, mut host Host) arc.Arc[ApiKeyState] {
	if app.global.len > 0 { return app.global[0].clone() }
	state := host.create_key_state(codestral_api_url(&app), codestral_api_key_env_var)
	app.global = [state.clone()]
	return state
}
pub fn codestral_api_key(app &App, mut host Host) ?arc.Arc[string] {
	if app.global.len == 0 { return none }
	return host.key(app.global[0].get(), codestral_api_url(app))
}
pub struct CredentialJob { state arc.Arc[ApiKeyState] url string }
pub fn load_codestral_api_key(mut app App, mut host Host) CredentialJob {
	return CredentialJob{url: codestral_api_url(&app), state: codestral_api_key_state(mut app, mut host)}
}
pub fn execute_credentials(job CredentialJob, mut host Host) ! { host.load_cached(job.state.clone(), job.url.clone())! }

pub fn (completion &CurrentCompletion) interpolate(snapshot &BufferSnapshot, mut host Host) ?[]Edit {
	edits := host.interpolate(&completion.snapshot, snapshot, completion.edits.get()) or { return none }
	if edits.len == 0 { return none }
	return edits
}

pub fn fetch_completion(client arc.Arc[HttpClient], api_key &string, prompt string,
	suffix string, model string, max_tokens ?u32, api_url string, mut host Host) !string {
	started := host.now_seconds()
	host.log('debug','Codestral: Requesting completion (model: ${model}, max_tokens: ${max_tokens})')
	request := CodestralRequest{model: model, prompt: prompt, suffix: if suffix == '' { none } else { suffix },
		max_tokens: max_tokens or { u32(350) }, temperature: f32(0.2), top_p: f32(1.0), stream: false}
	body := json2.encode(request)
	host.log('debug','Codestral: Sending FIM request')
	response := host.post(client.get(), HttpRequest{method:'POST',url:'${api_url}/v1/fim/completions',headers:{'Content-Type':'application/json','Authorization':'Bearer ${*api_key}'},body:body})!
	host.log('debug','Codestral: Response status: ${response.status_display}')
	status := response.status
	status_display := response.status_display.clone()
	text := host.read_text(response)!
	if status < 200 || status >= 300 { return error('Codestral API error: ${status_display} - ${text}') }
	decoded := json2.decode[CodestralResponse](text,strict:true)!
	elapsed := host.now_seconds() - started
	if decoded.choices.len > 0 {
		host.log('debug','Codestral: Completion received (${decoded.usage.completion_tokens} tokens, ${elapsed:.2f}s)')
		// Return just the completion text for insertion at cursor
		return decoded.choices[0].message.content.clone()
	}
	host.log('error','Codestral: No completion returned in response')
	return error('No completion returned from Codestral')
}

struct PendingRequest implements Drop { serial u64 cancelled arc.Atomic[bool] }
fn (mut pending PendingRequest) drop() { pending.cancelled.store(true); pending.cancelled.drop() }

pub struct CodestralEditPredictionDelegate {
	http arc.Arc[HttpClient]
mut:
	pending []PendingRequest
	current []CurrentCompletion
	serial u64
	notifications u64
}
pub fn new(client arc.Arc[HttpClient]) CodestralEditPredictionDelegate { return CodestralEditPredictionDelegate{http:client} }
pub fn name() string { return 'codestral' }
pub fn display_name() string { return 'Codestral' }
pub fn show_predictions_in_menu() bool { return true }
pub fn (_ &CodestralEditPredictionDelegate) icons() string { return 'AiMistral' }
pub fn (_ &CodestralEditPredictionDelegate) is_enabled(app &App,mut host Host) bool {
	if key := codestral_api_key(app,mut host) { drop_owned(key); return true }
	return false
}
pub fn (delegate &CodestralEditPredictionDelegate) is_refreshing() bool { return delegate.pending.len > 0 }
pub fn (delegate &CodestralEditPredictionDelegate) notification_count() u64 { return delegate.notifications }

pub struct RefreshJob {
	client arc.Arc[HttpClient]
	api_key arc.Arc[string]
	buffer arc.Arc[Buffer]
	snapshot BufferSnapshot
	cursor Anchor
	debounce_ns u64
	model string
	max_tokens ?u32
	api_url string
	serial u64
	cancelled arc.Atomic[bool]
}
pub struct RefreshResult { pub: serial u64 cancelled bool error string current []CurrentCompletion }

pub fn (mut delegate CodestralEditPredictionDelegate) refresh(buffer arc.Arc[Buffer],cursor Anchor,
	debounce_ns u64,app &App,mut host Host) ?RefreshJob {
	host.log('debug','Codestral: Refresh called (debounce_duration: ${debounce_ns}ns)')
	key := codestral_api_key(app,mut host) or { host.log('warn','Codestral: No API key configured, skipping refresh'); return none }
	snapshot := host.snapshot(buffer.get())
	// Check if current completion is still valid
	if delegate.current.len > 0 {
		if edits := delegate.current[0].interpolate(&snapshot,mut host) { drop_owned(edits); return none }
	}
	// Get settings
	model := if setting := app.settings.model { setting.clone() } else { 'codestral-latest' }
	delegate.serial++
	cancelled := arc.new_atomic(false)
	delegate.pending = [PendingRequest{serial:delegate.serial,cancelled:cancelled.clone()}]
	return RefreshJob{client:delegate.http.clone(),api_key:key,buffer:buffer,snapshot:snapshot,
		cursor:cursor,debounce_ns:debounce_ns,model:model,max_tokens:app.settings.max_tokens,
		api_url:codestral_api_url(app),serial:delegate.serial,cancelled:cancelled}
}

pub fn run_refresh(job RefreshJob,mut host Host) RefreshResult {
	if job.cancelled.load() { return RefreshResult{serial:job.serial,cancelled:true} }
	value := execute_refresh(&job,mut host) or {
		if job.cancelled.load() { return RefreshResult{serial:job.serial,cancelled:true} }
		host.log('error','Codestral: Failed to fetch completion: ${err.msg()}')
		return RefreshResult{serial:job.serial,error:err.msg()}
	}
	if job.cancelled.load() { return RefreshResult{serial:job.serial,cancelled:true} }
	return RefreshResult{serial:job.serial,current:value}
}

fn execute_refresh(job &RefreshJob,mut host Host) ![]CurrentCompletion {
	if job.debounce_ns > 0 { host.log('debug','Codestral: Debouncing for ${job.debounce_ns}ns'); host.timer(job.debounce_ns) }
	if job.cancelled.load() { return []CurrentCompletion{} }
	context := host.cursor_context(&job.snapshot,job.cursor,350,150)!
	if context.context_start > context.context_end || context.context_end > u64(context.excerpt.len) {
		return error('native context range is outside excerpt')
	}
	text := context.excerpt[int(context.context_start)..int(context.context_end)]
	relative := if context.cursor_offset_in_excerpt > context.context_start { context.cursor_offset_in_excerpt - context.context_start } else { u64(0) }
	cursor := int(if relative > u64(text.len) { u64(text.len) } else { relative })
	if cursor < text.len && text[cursor] & 0xc0 == 0x80 { return error('native context cursor is not a UTF-8 boundary') }
	completion := fetch_completion(job.client.clone(),job.api_key.get(),text[..cursor].clone(),text[cursor..].clone(),job.model.clone(),job.max_tokens,job.api_url.clone(),mut host)!
	if whitespace_only(&completion) { host.log('debug','Codestral: Completion was empty after trimming; ignoring'); return []CurrentCompletion{} }
	if job.cancelled.load() { return []CurrentCompletion{} }
	edits := arc.new(Edits{values:[Edit{start:job.cursor,end:job.cursor,text:arc.new(completion)}]})
	preview := host.preview(job.buffer.get(),edits.clone())!
	return [CurrentCompletion{snapshot:job.snapshot.clone(),edits:edits,edit_preview:preview}]
}

pub fn (mut delegate CodestralEditPredictionDelegate) complete(result RefreshResult) bool {
	if result.cancelled || delegate.pending.len == 0 || delegate.pending[0].serial != result.serial { return false }
	if result.current.len > 0 {
		mut retained := []CurrentCompletion{}
		for completion in result.current { retained << completion.clone() }
		delegate.current = retained
	}
	delegate.pending = []PendingRequest{}
	delegate.notifications++
	return true
}

pub fn (mut delegate CodestralEditPredictionDelegate) accept(mut host Host) {
	host.log('debug','Codestral: Completion accepted')
	delegate.pending = []PendingRequest{}
	delegate.current = []CurrentCompletion{}
}
pub fn (mut delegate CodestralEditPredictionDelegate) discard(mut host Host) {
	host.log('debug','Codestral: Completion discarded')
	delegate.pending = []PendingRequest{}
	delegate.current = []CurrentCompletion{}
}
pub fn (delegate &CodestralEditPredictionDelegate) suggest(buffer &Buffer,mut host Host) ?LocalPrediction {
	if delegate.current.len == 0 { return none }
	snapshot := host.snapshot(buffer)
	edits := delegate.current[0].interpolate(&snapshot,mut host) or { return none }
	if edits.len == 0 { return none }
	return LocalPrediction{edits:edits,edit_preview:delegate.current[0].edit_preview.clone()}
}

fn whitespace_only(value &string) bool {
	for ch in value.runes() {
		if !(ch in [`\t`,`\n`,`\v`,`\f`,`\r`,` `,rune(0x85),rune(0xa0),rune(0x1680),rune(0x2028),rune(0x2029),rune(0x202f),rune(0x205f),rune(0x3000)] || (ch >= 0x2000 && ch <= 0x200a)) { return false }
	}
	return true
}
