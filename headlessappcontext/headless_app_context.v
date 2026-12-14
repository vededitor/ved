// SPDX-License-Identifier: Apache-2.0
// Source: crates/gpui/src/app/headless_app_context.rs at 1ee5d079e0c70319134f3579db345be210b808bb.
module headlessappcontext

import os
import sync.arc
import strconv

pub struct Size { pub: width f32 height f32 }
pub struct WindowOptions { pub: x f32 y f32 size Size focus bool show bool }
pub struct WindowHandle { pub: id u64 }
pub struct EntityId { pub: id u64 }
pub struct Entity[T] implements Owned { pub: id EntityId }
pub struct Reservation[T] implements Owned { pub: id EntityId }
pub struct Context[T] { pub: entity_id EntityId }
pub struct Ui2App { pub: id u64 }
pub struct Ui2Window { pub: id u64 }
pub struct AnyView { pub: id u64 }
pub struct Screenshot { pub: width int height int rgba []u8 }
pub struct TextSystem { pub: name string }
pub struct AssetSource { pub: name string }
pub interface HeadlessRenderer { capture(window WindowHandle) !Screenshot }
pub struct RendererResult { pub: renderer ?HeadlessRenderer }
pub type RendererFactory = fn () !RendererResult
fn no_renderer() !RendererResult { return RendererResult{} }
// TestDispatcher and native UI2 application operations are external services.
// The UI2 adapter must provide deterministic queues, real text shaping and
// optional GPU screenshot capture; this module preserves the context's policy.
pub interface Ui2HeadlessHost {
 new_app(seed u64, text &TextSystem, assets &AssetSource, renderer_factory RendererFactory, http_fallback_status int, test_mode bool) !u64
 open_window(app_id u64, options WindowOptions, build WindowRootBuilder) !WindowHandle
 run_until_parked()
 scale_factor_changed(window WindowHandle, scale f32)
 advance_clock(nanoseconds i64)
 allow_parking(allowed bool)
 capture_screenshot(window WindowHandle) !Screenshot
 shutdown(app_id u64)
}
pub struct MissingUi2HeadlessHost {}
pub fn (_ &MissingUi2HeadlessHost) new_app(_ u64, _ &TextSystem, _ &AssetSource, _ RendererFactory, _ int, _ bool) !u64 { return error('UI2 headless platform is not attached') }
pub fn (_ &MissingUi2HeadlessHost) open_window(_ u64, _ WindowOptions, _ WindowRootBuilder) !WindowHandle { return error('UI2 headless window host is not attached') }
pub fn (_ &MissingUi2HeadlessHost) run_until_parked() {}
pub fn (_ &MissingUi2HeadlessHost) scale_factor_changed(_ WindowHandle, _ f32) {}
pub fn (_ &MissingUi2HeadlessHost) advance_clock(_ i64) {}
pub fn (_ &MissingUi2HeadlessHost) allow_parking(_ bool) {}
pub fn (_ &MissingUi2HeadlessHost) capture_screenshot(_ WindowHandle) !Screenshot { return error('UI2 headless renderer is not attached') }
pub fn (_ &MissingUi2HeadlessHost) shutdown(_ u64) {}

pub struct Dispatcher {
pub:
 seed u64
 host arc.Arc[Ui2HeadlessHost]
}
pub struct Executor {
pub:
 foreground bool
 dispatcher arc.Arc[Dispatcher]
}
pub struct HeadlessAppContext implements Drop {
pub mut:
 app Ui2App
mut:
 dispatcher arc.Arc[Dispatcher]
 text arc.Arc[TextSystem]
 background Executor
 foreground Executor
 assets arc.Arc[AssetSource]
 closed bool
}
// Read SEED at construction time, including when a test changes it between apps.
pub fn new_from_env(text arc.Arc[TextSystem], host Ui2HeadlessHost) !HeadlessAppContext {
 return with_asset_source_from_env(text,arc.new(AssetSource{}),host)
}
pub fn with_asset_source_from_env(text arc.Arc[TextSystem], assets arc.Arc[AssetSource], host Ui2HeadlessHost) !HeadlessAppContext {
 return with_platform_from_env(text,assets,no_renderer,host)
}
pub fn with_platform_from_env(text arc.Arc[TextSystem], assets arc.Arc[AssetSource], renderer_factory RendererFactory, host Ui2HeadlessHost) !HeadlessAppContext {
 seed_value := os.getenv('SEED')
 return with_platform(text,assets,renderer_factory,host,&seed_value)
}

pub fn new(text arc.Arc[TextSystem], host Ui2HeadlessHost, seed_value &string) !HeadlessAppContext {
 return with_platform(text,arc.new(AssetSource{}),no_renderer,host,seed_value)
}
pub fn with_asset_source(text arc.Arc[TextSystem], assets arc.Arc[AssetSource], host Ui2HeadlessHost, seed_value &string) !HeadlessAppContext {
 return with_platform(text,assets,no_renderer,host,seed_value)
}
pub fn with_platform(text arc.Arc[TextSystem], assets arc.Arc[AssetSource], renderer_factory RendererFactory, host Ui2HeadlessHost, seed_value &string) !HeadlessAppContext {
 // Rust's unsigned integer parser accepts one optional leading plus sign.
 // Keep V's strict digit and overflow checks for the remaining input.
 seed := if seed_value.starts_with('+') {
  strconv.parse_uint((*seed_value)[1..],10,64) or { u64(0) }
 } else {
  strconv.parse_uint(*seed_value,10,64) or { u64(0) }
 }
 owned_host := arc.new(host)
 id := owned_host.get().new_app(seed,text.get(),assets.get(),renderer_factory,404,true)!
 dispatcher := arc.new(Dispatcher{seed:seed,host:owned_host})
 return HeadlessAppContext{app:Ui2App{id:id},dispatcher:dispatcher.clone(),text:text,assets:assets,background:Executor{foreground:false,dispatcher:dispatcher.clone()},foreground:Executor{foreground:true,dispatcher:dispatcher}}
}
pub struct WindowRootBuilder implements Owned { pub: @[required] build fn (mut Ui2Window,mut Ui2App) EntityId }
pub struct WindowBuilder[T] implements Owned {
pub:
 @[required]
 build fn (mut Ui2Window, mut Ui2App) Entity[T]
}
pub fn (mut context HeadlessAppContext) open_window[T](size Size, builder WindowBuilder[T]) !WindowHandle {
 // UI2 invokes the consumed root builder only after creating the native test
 // window, so callbacks see that window rather than a provisional fake id.
 bridge := WindowRootBuilder{build:fn [builder] [T] (mut window Ui2Window,mut app Ui2App) EntityId {
  root := builder.build(mut window,mut app)
  return root.id
 }}
 return context.dispatcher.get().host.get().open_window(context.app.id,WindowOptions{size:size,focus:false,show:false},bridge)
}
pub fn (context &HeadlessAppContext) run_until_parked() { context.dispatcher.get().host.get().run_until_parked() }
pub fn (mut context HeadlessAppContext) simulate_window_scale_factor_change(window WindowHandle, scale f32) {
 context.dispatcher.get().host.get().scale_factor_changed(window,scale)
}
pub fn (context &HeadlessAppContext) advance_clock(nanoseconds i64) { context.dispatcher.get().host.get().advance_clock(nanoseconds) }
pub fn (context &HeadlessAppContext) allow_parking() { context.dispatcher.get().host.get().allow_parking(true) }
pub fn (context &HeadlessAppContext) forbid_parking() { context.dispatcher.get().host.get().allow_parking(false) }
pub fn (mut context HeadlessAppContext) capture_screenshot(window WindowHandle) !Screenshot { return context.dispatcher.get().host.get().capture_screenshot(window) }
// Borrowed accessors retain the context lifetime. They do not clone the Arc or
// executor; callers needing a retained text system clone that Arc explicitly.
pub fn (context &'a HeadlessAppContext) text_system['a]() &'a arc.Arc[TextSystem] { return &context.text }
pub fn (context &'a HeadlessAppContext) background_executor['a]() &'a Executor { return &context.background }
pub fn (context &'a HeadlessAppContext) foreground_executor['a]() &'a Executor { return &context.foreground }
pub fn (mut context HeadlessAppContext) shutdown() {
 if context.closed { return }
 context.closed = true
 // Shut down the app so windows are closed and entity handles are
 // released before the LeakDetector runs.
 context.dispatcher.get().host.get().shutdown(context.app.id)
}
fn (mut context HeadlessAppContext) drop() {
 context.shutdown()
 context.background.dispatcher.drop()
 context.foreground.dispatcher.drop()
 context.dispatcher.drop()
 context.text.drop()
 context.assets.drop()
}
pub struct AppUpdate[R] implements Owned { pub: @[required] call fn (mut Ui2App) R }
pub fn (mut context HeadlessAppContext) update[R](callback AppUpdate[R]) R {
 return callback.call(mut context.app)
}
pub struct EntityBuilder[T] implements Owned { pub: @[required] call fn (mut Context[T]) T }
pub struct EntityUpdate[T,R] implements Owned { pub: @[required] call fn (mut T,mut Context[T]) R }
pub struct EntityRead[T,R] implements Owned { pub: @[required] call fn (&T,&Ui2App) R }
pub struct WindowUpdate[R] implements Owned { pub: @[required] call fn (AnyView,mut Ui2Window,mut Ui2App) R }
pub struct CurrentWindowUpdate[R] implements Owned { pub: @[required] call fn (mut Ui2Window,mut Ui2App) R }
pub struct WindowRead[T,R] implements Owned { pub: @[required] call fn (Entity[T],&Ui2App) R }
pub struct GlobalRead[G,R] implements Owned { pub: @[required] call fn (&G,&Ui2App) R }
pub struct BackgroundJob[R] implements Owned { pub: @[required] call fn () R }
pub struct Task[R] implements Owned { pub: @[required] wait_fn fn () R }
pub fn (task Task[R]) wait() R { return task.wait_fn() }
// V has no generic interface methods. A typed callback table is the UI2 entity
// map/AppCell adapter for one T/R/G specialization. FnOnce callback records are
// consumed; borrowed entity handles remain usable after a context operation.
pub struct EntityApi[T,R,G] {
pub:
 @[required]
 new_entity_fn fn (mut Ui2App,EntityBuilder[T]) Entity[T]
 @[required]
 reserve_fn fn (mut Ui2App) Reservation[T]
 @[required]
 insert_fn fn (mut Ui2App,Reservation[T],EntityBuilder[T]) Entity[T]
 @[required]
 update_fn fn (mut Ui2App,&Entity[T],EntityUpdate[T,R]) R
 @[required]
 read_fn fn (&Ui2App,&Entity[T],EntityRead[T,R]) R
 @[required]
 window_update_fn fn (mut Ui2App,WindowHandle,WindowUpdate[R]) !R
 @[required]
 with_window_fn fn (mut Ui2App,EntityId,CurrentWindowUpdate[R]) ?R
 @[required]
 window_read_fn fn (&Ui2App,WindowHandle,WindowRead[T,R]) !R
 @[required]
 spawn_fn fn (&Executor,BackgroundJob[R]) Task[R]
 @[required]
 global_read_fn fn (&Ui2App,GlobalRead[G,R]) R
}
pub fn context_new[T,R,G](mut context HeadlessAppContext, api &EntityApi[T,R,G], builder EntityBuilder[T]) Entity[T] { return api.new_entity_fn(mut context.app,builder) }
pub fn reserve_entity[T,R,G](mut context HeadlessAppContext, api &EntityApi[T,R,G]) Reservation[T] { return api.reserve_fn(mut context.app) }
pub fn insert_entity[T,R,G](mut context HeadlessAppContext, api &EntityApi[T,R,G], reservation Reservation[T], builder EntityBuilder[T]) Entity[T] { return api.insert_fn(mut context.app,reservation,builder) }
pub fn update_entity[T,R,G](mut context HeadlessAppContext, api &EntityApi[T,R,G], handle &Entity[T], callback EntityUpdate[T,R]) R { return api.update_fn(mut context.app,handle,callback) }
pub fn as_mut[T](mut _context HeadlessAppContext, _handle &Entity[T]) &T { panic('Cannot use as_mut with HeadlessAppContext. Call update() instead.') }
pub fn read_entity[T,R,G](context &HeadlessAppContext, api &EntityApi[T,R,G], handle &Entity[T], callback EntityRead[T,R]) R { return api.read_fn(&context.app,handle,callback) }
pub fn update_window[T,R,G](mut context HeadlessAppContext, api &EntityApi[T,R,G], window WindowHandle, callback WindowUpdate[R]) !R { return api.window_update_fn(mut context.app,window,callback) }
pub fn with_window[T,R,G](mut context HeadlessAppContext, api &EntityApi[T,R,G], entity_id EntityId, callback CurrentWindowUpdate[R]) ?R { return api.with_window_fn(mut context.app,entity_id,callback) }
pub fn read_window[T,R,G](context &HeadlessAppContext, api &EntityApi[T,R,G], window WindowHandle, callback WindowRead[T,R]) !R { return api.window_read_fn(&context.app,window,callback) }
pub fn background_spawn[T,R,G](context &HeadlessAppContext, api &EntityApi[T,R,G], job BackgroundJob[R]) Task[R] { return api.spawn_fn(&context.background,job) }
pub fn read_global[T,R,G](context &HeadlessAppContext, api &EntityApi[T,R,G], callback GlobalRead[G,R]) R { return api.global_read_fn(&context.app,callback) }
