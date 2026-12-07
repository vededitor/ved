// vtest vflags: -ownership
module helloweb

import sync.arc

struct TestRuntime {
 scheduled arc.Atomic[int]
 cancelled arc.Atomic[int]
 notifications arc.Atomic[int]
 now arc.Atomic[i64]
}
fn (runtime &TestRuntime) schedule(job PrimeJob) u64 {_=job;return u64(runtime.scheduled.add(1))}
fn (runtime &TestRuntime) cancel(id u64) {_=id;runtime.cancelled.add(1)}
fn (runtime &TestRuntime) notify() {runtime.notifications.add(1)}
fn (runtime &TestRuntime) now_ms() f64 {return f64(runtime.now.load())}
fn make_runtime(scheduled &arc.Atomic[int],cancelled &arc.Atomic[int],clock &arc.Atomic[i64]) arc.Arc[TaskRuntime] {
 return arc.new(TaskRuntime(TestRuntime{scheduled:scheduled.clone(),cancelled:cancelled.clone(),notifications:arc.new_atomic(0),now:clock.clone()}))
}
fn test_prime_algorithm_ranges_and_number_formatting() {
 for value in [u64(0),1,4,9,25,49,121] {assert !is_prime(value)}
 for value in [u64(2),3,5,7,97,101] {assert is_prime(value)}
 assert count_primes_in_range(0,100)==25
 assert count_primes_in_range(100,100)==0
 assert format_number(0)=='0'
 assert format_number(1234567890)=='1,234,567,890'
 assert Preset.ten_million.value()==10000000
 assert Preset.fifty_million.label()=='50 M'
}
fn run_fixture(runtime arc.Arc[TaskRuntime]) {
 mut app:=new_app(runtime)
 assert !app.is_running()
 app.start_limit(101)
 assert app.is_running()
 app.select_preset(.hundred_million)
 assert app.selected_preset==.ten_million
 generation:=app.run_generation()
 for i in 0..12 {
  start:=u64(i*8)
  end:=if i==11 {u64(101)} else {start+8}
  app.complete_chunk(generation,count_primes_in_range(start,end),100)
 }
 assert app.current_run.total or {0}==25
 assert !app.is_running()
 assert app.history[0]=='π(101) = 25 (50 ms, 12 chunks)'
 tree:=app.render(1)
 assert tree.children.len==5
 assert tree.children[1].text=='Background threads: 2 · Chunks per run: 12'
 assert tree.children[4].children[0].text=='History'
 assert tree.children[3].children[0].children[0].text=='Found 25 primes below 101 in 50 ms'
 app.select_preset(.fifty_million)
 assert app.selected_preset==.fifty_million
 app.start_limit(3)
 app.complete_chunk(generation,99,100)
 assert app.current_run.chunks_done==0
}
fn test_chunk_completion_and_task_drop() {
 scheduled:=arc.new_atomic(0)
 cancelled:=arc.new_atomic(0)
 clock:=arc.new_atomic(i64(150))
 runtime:=make_runtime(&scheduled,&cancelled,&clock)
 run_fixture(runtime.clone())
 assert scheduled.load()==24
 assert cancelled.load()==24
 assert runtime.strong_count()==1
}
fn test_render_idle_running_buttons_and_progress() {
 scheduled:=arc.new_atomic(0)
 cancelled:=arc.new_atomic(0)
 clock:=arc.new_atomic(i64(0))
 mut app:=new_app(make_runtime(&scheduled,&cancelled,&clock))
 idle:=app.render(none)
 assert idle.children.len==4
 assert idle.children[2].children[2].text=='Count Primes'
 assert idle.children[2].children[1].children[0].style.background==accent_blue
 app.start_limit(120)
 app.complete_chunk(app.run_generation(),4,0)
 tree:=app.render(8)
 assert tree.children[2].children[2].text=='Running…'
 assert !tree.children[2].children[2].action.enabled
 assert !tree.children[2].children[1].children[0].action.enabled
 status:=&tree.children[3].children[0]
 assert status.children[0].text=='Searching up to 120 … 1/12 chunks  (8%)'
 assert status.children[2].children[0].style.background==accent_mauve
 assert status.children[2].children[1].style.background==bg_overlay
}
fn test_backend_precedence_exact_parameter_matching() {
 for pair in [BackendCase{'?backend=webgl',.web_gl},BackendCase{'?backend=webgl&backend=webgpu',.web_gpu},BackendCase{'?x=backend=webgpu',.auto},BackendCase{'?backend=WEBGPU',.auto},BackendCase{'',.auto}] {assert requested_backend(&pair.query)==pair.expected}
}
struct BackendCase {query string expected WebBackendPreference}
struct TestWeb {
 shutdowns arc.Atomic[int]
 activations arc.Atomic[int]
 font_failure bool
 window_failure bool
}
fn (web &TestWeb) web_init() {}
fn (web &TestWeb) search() !string {return '?backend=webgpu'.to_owned()}
fn (web &TestWeb) begin_application(backend WebBackendPreference) u64 {assert backend==.web_gpu;return 7}
fn (web &TestWeb) add_font(asset &string) ! {assert asset.ends_with('IBMPlexSans-Regular.ttf');if web.font_failure {return error('font unavailable')}}
fn (web &TestWeb) open_window(options WindowOptions) ! {assert options.width==640 && options.height==560 && options.centered;if web.window_failure {return error('window unavailable')}}
fn (web &TestWeb) activate(ignore_other_apps bool) {assert ignore_other_apps;web.activations.add(1)}
fn (web &TestWeb) log_error(message &string) {assert message.starts_with('failed to load application fonts:')}
fn (web &TestWeb) shutdown(id u64) {assert id==7;web.shutdowns.add(1)}
fn application_scope(runtime arc.Arc[WebRuntime],expected bool) {handle:=main_application(runtime) or {panic(err)};assert handle.initialized==expected}
fn test_application_lifetime_font_failure_and_window_error() {
 shutdowns:=arc.new_atomic(0)
 activations:=arc.new_atomic(0)
 runtime:=arc.new(WebRuntime(TestWeb{shutdowns:shutdowns.clone(),activations:activations.clone()}))
 application_scope(runtime.clone(),true)
 assert activations.load()==1 && shutdowns.load()==1
 assert runtime.strong_count()==1
 application_scope(arc.new(WebRuntime(TestWeb{shutdowns:shutdowns.clone(),activations:activations.clone(),font_failure:true})),false)
 assert activations.load()==1 && shutdowns.load()==2
 main_application(arc.new(WebRuntime(TestWeb{shutdowns:shutdowns.clone(),activations:activations.clone(),window_failure:true}))) or {assert err.msg().contains('failed to open window')}
 assert shutdowns.load()==3
}
