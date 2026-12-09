// vtest vflags: -ownership
module activetoolchain

import sync.arc

struct FixtureHost {
 buffer arc.Arc[BufferIdentity]
mut:
 saved string
 activated string
 notifications int
 selected bool
 fail_save bool
 track_release bool
}
fn (mut _ FixtureHost) subscribe_store(_ u64) {}
fn (mut _ FixtureHost) active_editor(_ u64) ?u64 { return 1 }
fn (mut h FixtureHost) editor_buffer(_ u64) ?arc.Arc[BufferIdentity] { return h.buffer.clone() }
fn (mut _ FixtureHost) buffer_file(_ u64) ?BufferFile { return BufferFile{worktree_id:4,parent:'src'} }
fn (mut h FixtureHost) subscribe_language_changed(_ u64) Subscription { if h.track_release { return subscription(42,tracked_release) }; return subscription(0,empty_release) }
fn (mut _ FixtureHost) buffer_language(_ u64) ?string { return 'Rust'.clone() }
fn (mut _ FixtureHost) toolchain_metadata(_ u64, _ &string) ?Metadata { return Metadata{term:'Compiler'} }
fn (mut _ FixtureHost) database_id(_ u64) ?u64 { return 5 }
fn (mut h FixtureHost) selected_toolchain(_ u64,_ u64,_ &string,_ &string) ?Toolchain { if h.selected { return Toolchain{name:'selected'} };return none }
fn (mut _ FixtureHost) available_toolchains(_ u64,_ u64,_ &string,_ &string) ?Toolchains {
 return Toolchains{root_path:'root',toolchains:[Toolchain{name:'detected'}],user_toolchains:[ScopedToolchains{scope:.global,toolchains:[Toolchain{name:'global'}]},ScopedToolchains{scope:.directory,toolchains:[Toolchain{name:'local'}]}]}
}
fn (mut _ FixtureHost) worktree_root(_ u64,_ u64) !RootPath { return RootPath{path:'/work'} }
fn (mut h FixtureHost) save_toolchain(_ u64, _ ?string,relative &string,choice &Toolchain) ! { if h.fail_save { return error('db failed') };h.saved=*relative+':'+choice.name }
fn (mut h FixtureHost) activate_toolchain(_ u64,_ u64,relative &string,choice &Toolchain) { h.activated=*relative+':'+choice.name }
fn (mut _ FixtureHost) toggle_selector(_ u64) {}
fn (mut h FixtureHost) notify() { h.notifications++ }
fn test_default_skips_global_persists_then_activates() {
 workspace := arc.new(WorkspaceIdentity{id:2})
 mut host := FixtureHost{buffer:arc.new(BufferIdentity{id:9})}
 mut active := new(workspace.downgrade(),mut host)
 active.set_active_pane_item(1,mut host)
 assert active.run_pending(mut host)
 view := active.render()
 assert view.label == 'local' && view.tooltip == 'Select Compiler'
 assert host.saved == 'root:local' && host.activated == 'root:local'
}
fn test_selected_shortcut_db_failure_and_stale_completion() {
 workspace := arc.new(WorkspaceIdentity{id:2})
 mut host := FixtureHost{buffer:arc.new(BufferIdentity{id:9}),selected:true}
 choice := active_toolchain(workspace.downgrade(),4,'src','Rust',mut host)?
 assert choice.name == 'selected' && host.saved == ''
 host.selected=false
 host.fail_save=true
 assert active_toolchain(workspace.downgrade(),4,'src','Rust',mut host) == none
 mut active := new(workspace.downgrade(),mut host)
 stale := TrackerResult{generation:0,toolchain:Toolchain{name:'late'}}
 assert !active.finish_tracker(stale,mut host)
 assert active.render().hidden
}

__global subscription_releases int
fn tracked_release(id u64) { assert id == 42; subscription_releases++ }
fn test_subscription_replacement_and_final_drop_release_native_owner() {
 subscription_releases=0
 workspace:=arc.new(WorkspaceIdentity{id:2})
 mut host:=FixtureHost{buffer:arc.new(BufferIdentity{id:9}),track_release:true}
 if true {
  mut active:=new(workspace.downgrade(),mut host)
  active.update_lister(1,mut host)
  active.update_lister(2,mut host)
  assert subscription_releases == 1
 }
 assert subscription_releases == 2
}
