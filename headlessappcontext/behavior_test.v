// vtest vflags: -ownership
module headlessappcontext

import os
import sync.arc

struct Host { events arc.Atomic[int] expected_seed u64 expected_assets string = 'assets' }
fn (host &Host) new_app(seed u64,text &TextSystem,assets &AssetSource,factory RendererFactory,status int,test_mode bool) !u64 {
 assert seed==host.expected_seed
 assert text.name=='real_text' && assets.name==host.expected_assets
 assert factory()!.renderer==none
 assert status==404 && test_mode
 host.events.add(1)
 return u64(99)
}
fn (_ &Host) open_window(app_id u64,options WindowOptions,build WindowRootBuilder) !WindowHandle {
 assert app_id==99 && options.x==0 && options.y==0 && !options.focus && !options.show
 assert options.size.width==640
 mut window:=Ui2Window{id:7}
 mut app:=Ui2App{id:app_id}
 root:=build.build(mut window,mut app)
 assert root.id==7
 return WindowHandle{id:7}
}
fn (host &Host) run_until_parked() {host.events.add(10)}
fn (host &Host) scale_factor_changed(window WindowHandle,scale f32) {assert window.id==7 && scale==2;host.events.add(100)}
fn (host &Host) advance_clock(ns i64) {assert ns==500;host.events.add(1000)}
fn (host &Host) allow_parking(allowed bool) {host.events.add(if allowed {10000}else{100000})}
fn (_ &Host) capture_screenshot(window WindowHandle) !Screenshot {assert window.id==7;return Screenshot{width:1,height:1,rgba:[u8(0),1,2,255]}}
fn (host &Host) shutdown(app_id u64) {assert app_id==99;host.events.add(1000000)}
fn make_context(events arc.Atomic[int],seed_value string,expected_seed u64) HeadlessAppContext {
 return with_asset_source(arc.new(TextSystem{name:'real_text'}),arc.new(AssetSource{name:'assets'}),Host{events:events,expected_seed:expected_seed},&seed_value) or {panic(err)}
}
fn test_headless_lifecycle_windows_and_scheduler() {
 events:=arc.new_atomic(0)
 {
  mut context:=make_context(events.clone(),'123',123)
  window:=context.open_window[int](Size{width:640,height:480},WindowBuilder[int]{build:fn (mut w Ui2Window,mut _ Ui2App) Entity[int] {return Entity[int]{id:EntityId{id:w.id}}}})!
  context.run_until_parked()
  context.simulate_window_scale_factor_change(window,2)
  context.advance_clock(500)
  context.allow_parking();context.forbid_parking()
  shot:=context.capture_screenshot(window)!
  assert shot.rgba==[u8(0),1,2,255]
  assert context.text_system().get().name=='real_text'
  assert !context.background_executor().foreground && context.foreground_executor().foreground
  assert context.background_executor().dispatcher.get().seed==123
  context.shutdown();context.shutdown()
 }
 assert events.load()==1111111
}
fn api() EntityApi[int,int,int] {
 return EntityApi[int,int,int]{
  new_entity_fn:fn (mut _ Ui2App,builder EntityBuilder[int]) Entity[int] {mut cx:=Context[int]{entity_id:EntityId{id:3}};assert builder.call(mut cx)==3;return Entity[int]{id:cx.entity_id}}
  reserve_fn:fn (mut _ Ui2App) Reservation[int] {return Reservation[int]{id:EntityId{id:4}}}
  insert_fn:fn (mut _ Ui2App,reservation Reservation[int],builder EntityBuilder[int]) Entity[int] {mut cx:=Context[int]{entity_id:reservation.id};assert builder.call(mut cx)==4;return Entity[int]{id:cx.entity_id}}
  update_fn:fn (mut _ Ui2App,entity &Entity[int],callback EntityUpdate[int,int]) int {mut value:=10;mut cx:=Context[int]{entity_id:entity.id};return callback.call(mut value,mut cx)}
  read_fn:fn (app &Ui2App,_ &Entity[int],callback EntityRead[int,int]) int {value:=11;return callback.call(&value,app)}
  window_update_fn:fn (mut app Ui2App,window WindowHandle,callback WindowUpdate[int]) !int {mut w:=Ui2Window{id:window.id};return callback.call(AnyView{id:3},mut w,mut app)}
  with_window_fn:fn (mut app Ui2App,id EntityId,callback CurrentWindowUpdate[int]) ?int {if id.id==0{return none};mut w:=Ui2Window{id:7};return callback.call(mut w,mut app)}
  window_read_fn:fn (app &Ui2App,_ WindowHandle,callback WindowRead[int,int]) !int {return callback.call(Entity[int]{id:EntityId{id:3}},app)}
  spawn_fn:fn (executor &Executor,job BackgroundJob[int]) Task[int] {assert !executor.foreground;return Task[int]{wait_fn:job.call}}
  global_read_fn:fn (app &Ui2App,callback GlobalRead[int,int]) int {global:=12;return callback.call(&global,app)}
 }
}
fn builder() EntityBuilder[int] {return EntityBuilder[int]{call:fn (mut cx Context[int]) int {return int(cx.entity_id.id)}}}
fn test_all_typed_app_context_adapters() {
 events:=arc.new_atomic(0)
 mut context:=make_context(events.clone(),'invalid',0)
 adapter:=api()
 assert context.background_executor().dispatcher.get().seed==0
 entity:=context_new(mut context,&adapter,builder())
 reservation:=reserve_entity(mut context,&adapter)
 inserted:=insert_entity(mut context,&adapter,reservation,builder())
 assert inserted.id.id==4
 assert update_entity(mut context,&adapter,&entity,EntityUpdate[int,int]{call:fn (mut value int,mut _ Context[int]) int {copied:=value;return copied+1}})==11
 assert read_entity(&context,&adapter,&entity,EntityRead[int,int]{call:fn (value &int,_ &Ui2App) int {return *value}})==11
 assert context.update[int](AppUpdate[int]{call:fn (mut app Ui2App) int {return int(app.id)}})==99
 assert update_window(mut context,&adapter,WindowHandle{id:7},WindowUpdate[int]{call:fn (view AnyView,mut w Ui2Window,mut _ Ui2App) int {return int(view.id+w.id)}})! ==10
 assert with_window(mut context,&adapter,entity.id,CurrentWindowUpdate[int]{call:fn (mut w Ui2Window,mut _ Ui2App) int {return int(w.id)}})? ==7
 assert read_window(&context,&adapter,WindowHandle{id:7},WindowRead[int,int]{call:fn (e Entity[int],_ &Ui2App) int {return int(e.id.id)}})! ==3
 task_result := background_spawn(&context,&adapter,BackgroundJob[int]{call:fn () int {return 42}}).wait()
 assert task_result == 42
 assert read_global(&context,&adapter,GlobalRead[int,int]{call:fn (g &int,_ &Ui2App) int {return *g}})==12
}

struct SeedCase { value string expected u64 }
fn test_seed_matches_rust_unsigned_decimal_parsing() {
 cases := [
  SeedCase{value:'+123',expected:123},
  SeedCase{value:'+0',expected:0},
  SeedCase{value:'+18446744073709551615',expected:u64(18446744073709551615)},
  SeedCase{value:'18446744073709551615',expected:u64(18446744073709551615)},
  SeedCase{value:'18446744073709551616',expected:0},
  SeedCase{value:'+18446744073709551616',expected:0},
  SeedCase{value:'++123',expected:0},
  SeedCase{value:'+',expected:0},
  SeedCase{value:'-1',expected:0},
  SeedCase{value:'-0',expected:0},
  SeedCase{value:' 123',expected:0},
  SeedCase{value:'123 ',expected:0},
  SeedCase{value:'+ 123',expected:0},
  SeedCase{value:'1_23',expected:0},
  SeedCase{value:'',expected:0},
 ]
 events := arc.new_atomic(0)
 for case in cases {
  context := make_context(events.clone(),case.value.clone(),case.expected)
  assert context.background_executor().dispatcher.get().seed == case.expected
 }
 assert events.load() == cases.len * 1000001
}

fn check_dispatchers(app HeadlessAppContext, expected u64) {
 assert app.background_executor().dispatcher.get().seed == expected
 assert app.foreground_executor().dispatcher.get().seed == expected
}

fn test_environment_seed_is_read_for_each_context() {
 previous := os.getenv_opt('SEED')
 defer {
  if value := previous {
   os.setenv('SEED',value,true)
  } else {
   os.unsetenv('SEED')
  }
 }
 events := arc.new_atomic(0)
 os.unsetenv('SEED')
 check_dispatchers(new_from_env(arc.new(TextSystem{name:'real_text'}),
  Host{events:events.clone(),expected_assets:''})!,0)
 os.setenv('SEED','+42',true)
 check_dispatchers(with_asset_source_from_env(arc.new(TextSystem{name:'real_text'}),
  arc.new(AssetSource{name:'assets'}),Host{events:events.clone(),expected_seed:42})!,42)
 os.setenv('SEED','invalid',true)
 check_dispatchers(with_platform_from_env(arc.new(TextSystem{name:'real_text'}),
  arc.new(AssetSource{name:'assets'}),no_renderer,Host{events:events.clone()})!,0)
 assert events.load() == 3000003
}

fn test_explicit_renderer_failure_propagates_before_app_start() {
 events := arc.new_atomic(0)
 factory := fn () !RendererResult { return error('renderer initialization failed') }
 seed := '7'
 with_platform(arc.new(TextSystem{name:'real_text'}),arc.new(AssetSource{name:'assets'}),
  factory,Host{events:events.clone(),expected_seed:7},&seed) or {
  assert err.msg() == 'renderer initialization failed'
  assert events.load() == 0
  return
 }
 assert false
}
