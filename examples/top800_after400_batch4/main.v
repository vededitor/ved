module main

import modules.network.proxyallowlist
import modules.network.httpclientcore
import modules.application.githubreleases
import modules.llm.providers.xaiprovider
import modules.llm.providers.anthropiccompatible
import modules.llm.providers.openaisubscribedprovider

import modules.theme.icontheme
import modules.language.availablelanguages
import modules.ui.aisettingitem
import tooling.compliancereport
import modules.language.languages.languagesinit
import modules.language.languages.vtslsadapter
import modules.language.languagediagnostic
import modules.foundation.sumtreemap
import modules.foundation.pathcomponents
import modules.language.languageoutline
import modules.tasks.taskdebugformat
import modules.gpui.gpuisubscription
import modules.gpui.gpuiactions
import modules.agent.edit_prediction.predictionmetrics
import sync.arc

struct SubscriptionSmokeVisitor {}

fn (mut visitor SubscriptionSmokeVisitor) call(mut value gpuisubscription.CallbackValue[int]) bool {
	current := value.value
	assert current == 7
	return true
}

fn smoke_toolchain_ports() {
	pattern_text := '*.example.com'
	pattern := proxyallowlist.parse(&pattern_text) or { panic(err) }
	list := proxyallowlist.from_patterns([pattern])
	host := 'api.example.com'
	assert list.allows(&host) && list.patterns().len == 1

	headers := httpclientcore.new_custom_headers([httpclientcore.Header{name: 'x-zed', value: 'v'}])
	assert headers.iter().len == 1
	client := httpclientcore.new_with_parsed_url(httpclientcore.new_client(httpclientcore.new_blocked()), 'https://zed.dev', none)
	path := '/models'
	query := []httpclientcore.QueryPair{}
	url := client.build_zed_api_url(&path, &query) or { panic(err) }
	assert url.value == 'https://api.zed.dev/models'

	hash := githubreleases.new_hashing_writer() or { panic(err) }
	assert hash.hex_digest() or { panic(err) } == 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'

	xai := xaiprovider.new_default_provider(xaiprovider.UnavailableRuntime{}, xaiprovider.XAiSettings{})
	assert xai.provided_models().len == 6
	assert (xai.default_model() or { panic('missing default') }).id == 'grok-4.7'

	available := anthropiccompatible.AvailableModel{name: 'claude', max_tokens: 1000000, mode: anthropiccompatible.Mode{kind: .adaptive}}
	anthropic_model := anthropiccompatible.available_model_to_anthropic_model(&available)
	assert anthropic_model.supported_effort_levels.len == 5 && anthropic_model.max_output_tokens == 4096

	subscribed := openaisubscribedprovider.new_provider(openaisubscribedprovider.UnavailableRuntime{})
	view := subscribed.settings_view() or { panic('missing view') }
	assert view.view.render().button_label == 'Sign In'
}

fn smoke_config_ports() {
	it := icontheme.default_icon_theme()
	assert it.get().file_suffixes['rs'] == 'rust'
	mut al := availablelanguages.new_available_languages(availablelanguages.MatchServices{})
	al.register(arc.new('Rust'.to_owned()), none,
		arc.new(availablelanguages.LanguageMatcher{path_suffixes: ['rs']}), false, none,
		arc.new(availablelanguages.Loader(availablelanguages.MissingLoader{})), .native) or { panic('register') }
	al_query := 'rust'
	assert (al.find_by_name(&al_query) or { panic('lookup') }) == al.languages[0].id()
	ai := aisettingitem.new_item('server', 'Zed', .running, .extension).render()
	assert ai.id == 'server' && ai.children.len == 1
	cr := compliancereport.report_from_entries([
		compliancereport.new_entry(compliancereport.CommitDetails{title: 'Checked', author: 'User', pr_number: u64(1)},
			compliancereport.ReviewResult{kind: .reviewed, description: 'Approved'})
	])
	assert cr.summary().reviewed_prs == 1
	assert cr.markdown().contains('## Successful commits')
	li_host := languagesinit.Host{config: fn (name &string, _ bool) !languagesinit.LanguageConfig {
		return languagesinit.LanguageConfig{name: name.clone()}
	}}
	li_name := 'Rust'
	assert (languagesinit.load_config(&li_host, &li_name, false) or { panic(err) }).name == 'Rust'
	vt_message := "Type 'string'"
	assert (vtslsadapter.enhance_diagnostic_message(&vt_message) or { panic('diagnostic') }) == 'Type `string`'
	vt_path := 'vtsls.js'
	assert vtslsadapter.typescript_server_binary_arguments(&vt_path) == ['vtsls.js', '--stdio']
}

fn smoke_core_ports() {
	p := '/one/two'.to_owned()
	mut pc := pathcomponents.new_components(.unix, &p)
	assert (pc.next() or { panic('root') }).kind == .root_dir
	assert *pc.as_path() == 'one/two'
	dm := languagediagnostic.plain('hello'.to_owned())
	assert *dm.as_str() == 'hello'
	mut tm := sumtreemap.new_map[int, string]()
	tm.insert(1, 'one'.to_owned())
	k := 1
	assert *(tm.get(&k) or { panic('map') }) == 'one'
	ol := languageoutline.new_outline([languageoutline.new_item[int](0, 'function')])
	oq := 'function'
	om := ol.find_most_similar(&oq) or { panic('outline') }
	assert *om.item.get().text.get() == 'function'
	tcp := taskdebugformat.TcpArgumentsTemplate{port: u16(8080)}
	assert tcp.host() == '127.0.0.1'
	assert (tcp.to_proto().port or { panic('port') }) == 8080
	subscribers := gpuisubscription.new_single_subscriber_set[int]()
	subscription := subscribers.insert(7)
	mut visitor := SubscriptionSmokeVisitor{}
	subscribers.retain(mut visitor)
	drop_owned(subscription)
}

fn smoke_actions_and_metrics() {
	registry := gpuiactions.default_action_registry()
	name := 'zed::NoAction'.to_owned()
	action := registry.build_action(&name, none) or { panic(err) }
	assert gpuiactions.is_no_action(&action)
	assert !gpuiactions.is_unbind(&action)
	copy := action.boxed_clone()
	assert action.partial_eq(&copy)
	score := predictionmetrics.PredictionScore{delta_chr_f: 42}
	input := predictionmetrics.summary_input(&score, none, uint(128))
	summary := predictionmetrics.compute_summary([input])
	assert summary.total_examples == 1 && summary.avg_delta_chr_f == 42
	assert (summary.total_retrieved_context_bytes or { panic('context bytes') }) == 128
}

fn main() {
	smoke_toolchain_ports()
	smoke_config_ports()
	smoke_core_ports()
	smoke_actions_and_metrics()
	println('top800 after-400 batch 4: all 20 module integration checks passed')
}
