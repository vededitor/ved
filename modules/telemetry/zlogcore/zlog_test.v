// vtest vflags: -ownership
module zlogcore

import sync.arc
import modules.telemetry.zlogfilter
import modules.telemetry.zlogsink

fn test_environment_precedence_and_initialization_order() {
	registered := arc.new_atomic(false)
	registration := registered.clone()
	maximum := arc.new_atomic(0)
	level_set := maximum.clone()
	hooks := Hooks{
		set_logger:fn [registration] () ! { if !registration.compare_and_swap(false,true) { return error('already registered') } }
		set_max_level:fn [level_set] (level zlogsink.Level) { level_set.store(int(level)) }
		get_env:fn (name &string) ?string { return match *name { 'ZED_LOG' { 'debug'.to_owned() } 'RUST_LOG' { 'error'.to_owned() } else { none } } }
		parse_filter:fn (text &string) !zlogfilter.EnvFilter { assert *text == 'debug'; return zlogfilter.EnvFilter{level_global:zlogfilter.LevelFilter.debug} }
	}
	runtime := new_runtime(zlogfilter.new_filter(),zlogsink.new_sink(zlogsink.Backend{}),hooks)
	assert (runtime.get_env_config() or { panic('missing env') }) == 'debug'
	runtime.try_init('info'.to_owned()) or { panic(err) }
	assert registered.load() && maximum.load() == int(zlogsink.Level.trace)
	logger := Zlog{}
	assert logger.enabled(.debug,&runtime)
	assert !logger.enabled(.trace,&runtime)
	runtime.try_init(none) or { assert err.msg() == 'already registered'; return }
	assert false
}

fn test_environment_ci_presence_and_absence() {
	ci := new_runtime(zlogfilter.new_filter(),zlogsink.new_sink(zlogsink.Backend{}),Hooks{
		get_env:fn (name &string) ?string { if *name == 'CI' { return ''.to_owned() }; return none }
	})
	assert (ci.get_env_config() or { panic('missing CI level') }) == 'info'
	empty := new_runtime(zlogfilter.new_filter(),zlogsink.new_sink(zlogsink.Backend{}),Hooks{get_env:fn (_ &string) ?string { return none }})
	assert empty.get_env_config() == none
	empty.init_test()
}

fn test_scopes_unicode_and_lazy_disabled_messages() {
	path := 'my_speedy_⚡️_crate::some_module'
	assert *extract_crate_name_from_module_path(&path) == 'my_speedy_⚡️_crate'
	logger := default_logger(&path)
	child := 'child'
	scoped_logger_value := scoped_logger(&logger,&child)
	assert logger.scope[1] == '' && scoped_logger_value.scope[1] == 'child'
	runtime := new_runtime(zlogfilter.new_filter(),zlogsink.new_sink(zlogsink.Backend{}),Hooks{})
	trace(&logger,&runtime,&path,1,fn () string { panic('disabled message must not be evaluated') })
	scopes := ['one'.to_owned(),'two'.to_owned()]
	view := scope_ref_new(&scopes)
	assert view.len() == 4 && *view.at(0) == 'one' && *view.at(2) == ''
	assert scope_new(&scopes)[1] == 'two'
}

fn test_timer_drop_end_and_strict_warning_threshold() {
	traces := arc.new_atomic(0)
	trace_count := traces.clone()
	warnings := arc.new_atomic(0)
	warning_count := warnings.clone()
	clock := arc.new_atomic(i64(0))
	clock_source := clock.clone()
	sink := zlogsink.new_sink(zlogsink.Backend{
		write_console:fn [trace_count,warning_count] (_ bool,text &string) ! {
			if text.contains('WARN ') { warning_count.add(1); assert text.contains('Which was longer than the expected limit of 4ms') }
			if text.contains('TRACE') { trace_count.add(1) }
		}
	})
	sink.init_output_stdout()
	filter := zlogfilter.new_filter()
	filter.init_env_filter(zlogfilter.EnvFilter{level_global:zlogfilter.LevelFilter.trace})
	settings := map[string]string{}
	filter.refresh_from_settings(&settings)
	runtime := new_runtime(filter,sink,Hooks{monotonic_now:fn [clock_source] () i64 { return clock_source.add(5_000_000) }})
	path := 'timers'
	logger := default_logger(&path)
	name := 'work'
	new_timer(&runtime,&logger,&name).warn_if_gt(4_000_000).end()
	assert warnings.load() == 1
	new_timer(&runtime,&logger,&name).warn_if_gt(5_000_000).end()
	assert traces.load() == 1
	mut timer := new_timer(&runtime,&logger,&name)
	timer.finish()
	timer.finish()
	drop_owned(timer)
	assert traces.load() == 2
	assert format_duration(1234567890) == '1.23456789s'
	assert format_duration(1050) == '1.05µs'
}
