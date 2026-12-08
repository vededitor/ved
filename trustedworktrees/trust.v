module trustedworktrees

// Trust is scoped to a worktree store and a remote host. Invisible worktrees are
// internal editor directories and bypass trust checks. Directory and absolute
// path grants also authorize single-file worktrees on the same host.
pub enum TrustKind { worktree absolute_path }

pub struct PathTrust implements IClone {
pub:
 kind TrustKind
 worktree_id u64
 path string
}
pub fn worktree_trust(id u64) PathTrust { return PathTrust{worktree_id:id} }
pub fn absolute_trust(path string) PathTrust { return PathTrust{kind:.absolute_path,path:path} }

pub struct ProtoPathTrust implements IClone {
pub:
 present bool
 kind TrustKind
 worktree_id u64
 path string
}
pub fn (path &PathTrust) to_proto() ProtoPathTrust {
 return ProtoPathTrust{present:true,kind:path.kind,worktree_id:path.worktree_id,path:path.path.clone()}
}
pub fn from_proto(value ProtoPathTrust) ?PathTrust {
 if !value.present { return none }
 return PathTrust{kind:value.kind,worktree_id:value.worktree_id,path:value.path.clone()}
}

// Snapshot supplied by the missing WorktreeStore entity adapter. Updating the
// snapshot never changes an entity's identity. Removing a store marks it dead.
pub struct Worktree implements IClone {
pub:
 id u64
 path string
 single_file bool
 visible bool = true
}
pub struct Client implements IClone {
pub:
 name string
 project_id u64
}
pub struct StoreData implements IClone {
pub:
 id u64
 host string // empty is the local host; remote identities must be stable
 windows bool
pub mut:
 alive bool = true
 upstream ?Client
 downstream ?Client
 worktrees []Worktree
}
pub struct DbPaths implements IClone {
pub:
 host string
pub mut:
 paths []string
}
pub enum EventKind { trusted restricted }
pub struct TrustEvent implements IClone {
pub:
 kind EventKind
 store_id u64
 paths []PathTrust
}
pub struct RpcMessage implements IClone {
pub:
 client Client
 kind EventKind
 store_id u64
 paths []ProtoPathTrust
}
struct StoreState implements IClone {
mut:
 data StoreData
 trusted []PathTrust
 restricted []u64
}
pub struct TrustedWorktreesStore {
pub mut:
 trust_all bool
mut:
 db []DbPaths
 stores []StoreState
 events []TrustEvent
 messages []RpcMessage
 serialization_generation u64
}
pub struct TrustedWorktrees {
mut:
 initialized bool
 store TrustedWorktreesStore
}

pub fn new_store(db []DbPaths) TrustedWorktreesStore { return TrustedWorktreesStore{db:db} }
// Initialization is idempotent, as gpui's optional global is in the Rust source.
pub fn init(mut global TrustedWorktrees, db []DbPaths) {
 if !global.initialized { global.store=new_store(db); global.initialized=true }
}
pub fn (global &TrustedWorktrees) try_get_global() ?&TrustedWorktreesStore {
 if !global.initialized { return none }
 return &global.store
}
pub fn (global &TrustedWorktrees) has_restricted_worktrees(store_id u64) bool {
 return global.initialized && global.store.has_restricted_worktrees(store_id)
}
pub fn track_worktree_trust(mut global TrustedWorktrees, data StoreData) {
 if !global.initialized { return }
 id:=data.id
 global.store.add_worktree_store(data)
 index:=global.store.store_index(id) or { return }
 state:=global.store.stores[index].clone()
 if upstream:=state.data.upstream {
  global.store.send(&upstream,.trusted,id,&state.trusted)
 }
}
fn (store &TrustedWorktreesStore) store_index(id u64) ?int {
 for index,state in store.stores { if state.data.id==id && state.data.alive { return index } }
 return none
}
fn worktree(data &StoreData,id u64) ?Worktree {
 for item in data.worktrees { if item.id==id { return item.clone() } }
 return none
}
fn append_unique_trust(mut paths []PathTrust, path PathTrust) {
 for existing in paths { if existing==path { return } }
 paths << path
}
fn append_unique_string(mut paths []string,path &string) {
 if *path !in paths { paths << path.clone() }
}
fn path_parts(path &string,windows bool) []string {
 normalized:=if windows { path.replace('\\','/') } else { path.clone() }
 // Component boundaries matter: /home/a does not contain /home/ab.
 mut parts:=[]string{}
 for part in normalized.split('/') { if part!='.' && part!='' { parts << part.clone() } }
 if normalized.starts_with('/') { parts.prepend('/') }
 return parts
}
fn starts_with_path(path &string,prefix &string,windows bool,ignore_case bool) bool {
 a:=path_parts(path,windows); b:=path_parts(prefix,windows)
 if b.len>a.len { return false }
 for i,item in b {
  if ignore_case { if a[i].to_lower()!=item.to_lower() { return false } }
  else if a[i]!=item { return false }
 }
 return true
}
pub fn starts_with_ignoring_ascii_case(path &string,prefix &string) bool {
 // Rust compares only ASCII case; bytes outside ASCII stay unchanged.
 a:=path_parts(path,true);b:=path_parts(prefix,true)
 if b.len>a.len { return false }
 for i,item in b { if ascii_lower(&a[i])!=ascii_lower(&item) { return false } }
 return true
}
fn ascii_lower(value &string) string {
 mut bytes:=value.bytes()
 for i,ch in bytes { if ch>=`A` && ch<=`Z` { bytes[i]=ch+32 } }
 return bytes.bytestr()
}
pub fn find_worktree_in_store(data &StoreData,abs_path &string) ?Worktree {
 // An ancestor match is insufficient: only the empty relative path identifies a root.
 for item in data.worktrees { if path_parts(&item.path,data.windows)==path_parts(abs_path,data.windows) { return item.clone() } }
 return none
}
pub fn (store &TrustedWorktreesStore) has_restricted_worktrees(id u64) bool {
 index:=store.store_index(id) or { return false }
 for restricted in store.stores[index].restricted {
  if worktree(&store.stores[index].data,restricted)!=none { return true }
 }
 return false
}
pub fn (mut store TrustedWorktreesStore) add_worktree_store(data StoreData) {
 mut states:=[]StoreState{}
 for state in store.stores { if state.data.alive { states << state.clone() } }
 store.stores=states
 id:=data.id
 mut grants:=[]PathTrust{}
 for entry in store.db { if entry.host==data.host { for path in entry.paths { append_unique_trust(mut grants,absolute_trust(path.clone())) } } }
 if index:=store.store_index(id) { for grant in store.stores[index].trusted { append_unique_trust(mut grants,grant.clone()) } }
 mut resolved:=[]PathTrust{}
 for grant in grants {
  if grant.kind==.absolute_path {
   if found:=find_worktree_in_store(&data,&grant.path) { append_unique_trust(mut resolved,worktree_trust(found.id));continue }
  }
  append_unique_trust(mut resolved,grant.clone())
 }
 if index:=store.store_index(id) { store.stores[index].data=data;store.stores[index].trusted=resolved }
 else { store.stores << StoreState{data:data,trusted:resolved} }
}
pub fn (mut store TrustedWorktreesStore) update_worktrees(id u64,items []Worktree) {
 if index:=store.store_index(id) { store.stores[index].data.worktrees=items }
}
pub fn (mut store TrustedWorktreesStore) remove_store(id u64) {
 if index:=store.store_index(id) { store.stores[index].data.alive=false }
}
fn (mut store TrustedWorktreesStore) send(client &Client,kind EventKind,id u64,paths &[]PathTrust) {
 if paths.len==0 { return }
 mut wire:=[]ProtoPathTrust{}
 for path in paths { wire << path.to_proto() }
 store.messages << RpcMessage{client:client.clone(),kind:kind,store_id:id,paths:wire}
}
// Trusting a directory subsumes single-file grants. An absolute ancestor subsumes
// directory worktrees; it also releases all explicitly restricted single files.
pub fn (mut store TrustedWorktreesStore) trust(id u64,paths []PathTrust) ! {
 index:=store.store_index(id) or { return error('unknown worktree store') }
 state:=store.stores[index].clone()
 mut incoming:=paths.clone()
 mut all:=paths.clone()
 for path in state.trusted { append_unique_trust(mut all,path.clone()) }
 mut files:=[]u64{};mut directories:=[]Worktree{};mut absolute:=[]string{}
 mut remaining:=state.restricted.clone()
 for path in all {
  if path.kind==.worktree {
   remaining=remaining.filter(it!=path.worktree_id)
   if item:=worktree(&state.data,path.worktree_id) {
    if item.single_file { if item.id !in files { files << item.id } }
    else { directories << item.clone() }
   }
  } else {
   is_absolute:=if state.data.windows { path.path.starts_with('\\\\') || (path.path.len>=3 && path.path[1]==`:` && path.path[2] in [`\\`,`/`]) } else { path.path.starts_with('/') }
   if !is_absolute { return error('Cannot trust non-absolute path ${path.path}') }
   if item:=find_worktree_in_store(&state.data,&path.path) {
    if item.single_file { if item.id !in files { files << item.id } }
    else { directories << item.clone() }
   }
   append_unique_string(mut absolute,&path.path)
  }
 }
 mut directory_grants:=[]Worktree{}
 for directory in directories {
  mut subsumed:=false
  for path in absolute { if starts_with_path(&directory.path,&path,state.data.windows,false) { subsumed=true;break } }
  if !subsumed { directory_grants << directory.clone() }
 }
 if directory_grants.len>0 { files.clear() }
 mut still_restricted:=[]u64{}
 for restricted in remaining {
  item:=worktree(&state.data,restricted) or { continue }
  mut retain:=(!item.single_file || directory_grants.len==0)
  // An absolute grant transitively trusts every single-file worktree on this host.
  if item.single_file && absolute.len>0 { retain=false }
  for path in absolute { if starts_with_path(&item.path,&path,state.data.windows,false) { retain=false;break } }
  if retain { still_restricted << restricted } else { append_unique_trust(mut incoming,worktree_trust(restricted)) }
 }
 mut grants:=[]PathTrust{}
 for path in absolute { append_unique_trust(mut grants,absolute_trust(path.clone())) }
 for item in directory_grants { append_unique_trust(mut grants,worktree_trust(item.id)) }
 for item in files { append_unique_trust(mut grants,worktree_trust(item)) }
 store.stores[index].trusted=grants
 store.stores[index].restricted=still_restricted
 if client:=state.data.upstream { store.send(&client,.trusted,id,&incoming) }
 store.events << TrustEvent{kind:.trusted,store_id:id,paths:incoming}
}
// Restriction deliberately accepts worktree identities only.
pub fn (mut store TrustedWorktreesStore) restrict(id u64,paths []PathTrust) ! {
 index:=store.store_index(id) or { return error('unknown worktree store') }
 mut restricted:=[]PathTrust{}
 for path in paths {
  if path.kind!=.worktree { return error('Unexpected: cannot restrict an abs path') }
  if path.worktree_id !in store.stores[index].restricted { store.stores[index].restricted << path.worktree_id }
  append_unique_trust(mut restricted,path.clone())
 }
 store.events << TrustEvent{kind:.restricted,store_id:id,paths:restricted}
}
// The first failed check emits restriction and notifies both upstream and downstream.
// Already restricted entries do not emit again; trust_all does not mutate persistence.
pub fn (mut store TrustedWorktreesStore) can_trust(id u64,worktree_id u64) bool {
 if store.trust_all { return true }
 index:=store.store_index(id) or { return false }
 state:=store.stores[index].clone()
 item:=worktree(&state.data,worktree_id) or { return false }
 // Internal editor directories (for example keymap-editor temporary files) bypass checks.
 if !item.visible { return true }
 if worktree_id in state.restricted { return false }
 for grant in state.trusted {
  if grant.kind==.worktree {
   if grant.worktree_id==worktree_id { return true }
   if other:=worktree(&state.data,grant.worktree_id) {
    if starts_with_path(&item.path,&other.path,state.data.windows,false) || (item.single_file && !other.single_file) { return true }
   }
  } else if item.single_file || starts_with_path(&item.path,&grant.path,state.data.windows,false) { return true }
 }
 store.stores[index].restricted << worktree_id
 paths:=[worktree_trust(worktree_id)]
 if client:=state.data.downstream { store.send(&client,.restricted,id,&paths) }
 if client:=state.data.upstream { store.send(&client,.restricted,id,&paths) }
 store.events << TrustEvent{kind:.restricted,store_id:id,paths:paths}
 return false
}
// The UI prefers directory restrictions; single-file paths are shown only if no
// restricted directory remains in this store.
pub fn (store &TrustedWorktreesStore) restricted_worktrees(id u64) []Worktree {
 index:=store.store_index(id) or { return []Worktree{} }
 mut files:=[]Worktree{};mut directories:=[]Worktree{}
 for restricted in store.stores[index].restricted {
  if item:=worktree(&store.stores[index].data,restricted) {
   if item.single_file { files << item.clone() } else { directories << item.clone() }
  }
 }
 if directories.len>0 { return directories }
 return files
}
pub fn (mut store TrustedWorktreesStore) clear_trusted_paths() {
 for i in 0..store.stores.len { store.stores[i].trusted.clear() }
 store.db.clear()
}
pub fn (mut store TrustedWorktreesStore) auto_trust_all() {
 mut ids:=[]u64{};mut grants:=[][]PathTrust{}
 for state in store.stores {
  if !state.data.alive { continue }
  mut paths:=[]PathTrust{}
  for id in state.restricted { paths << worktree_trust(id) }
  if paths.len>0 { ids << state.data.id;grants << paths }
 }
 for i in 0..store.stores.len { store.stores[i].restricted.clear() }
 for i,id in ids { store.trust(id,grants[i].clone()) or {} }
}
fn merge_db(mut db []DbPaths,host &string,path &string) {
 for i in 0..db.len { if db[i].host==*host { append_unique_string(mut db[i].paths,path);return } }
 db << DbPaths{host:host.clone(),paths:[path.clone()]}
}
pub fn (mut store TrustedWorktreesStore) trusted_paths_for_serialization() []DbPaths {
 mut result:=[]DbPaths{}
 for state in store.stores {
  if !state.data.alive { continue }
  for grant in state.trusted {
   if grant.kind==.absolute_path { merge_db(mut result,&state.data.host,&grant.path) }
   else if item:=worktree(&state.data,grant.worktree_id) { merge_db(mut result,&state.data.host,&item.path) }
  }
 }
 for entry in store.db { for path in entry.paths { merge_db(mut result,&entry.host,&path) } }
 store.db=result.clone()
 return result
}
pub struct SerializationJob {
pub:
 generation u64
 paths []DbPaths
}
// The returned owner replaces the old serialization task in the application
// adapter. The callback receives an independent persistence snapshot.
pub fn (mut store TrustedWorktreesStore) schedule_serialization() SerializationJob {
 store.serialization_generation++
 paths:=store.trusted_paths_for_serialization()
 return SerializationJob{generation:store.serialization_generation,paths:paths}
}
pub fn (mut store TrustedWorktreesStore) take_events() []TrustEvent { events:=store.events;store.events=[]TrustEvent{};return events }
pub fn (mut store TrustedWorktreesStore) take_messages() []RpcMessage { messages:=store.messages;store.messages=[]RpcMessage{};return messages }
pub fn (store &TrustedWorktreesStore) grants(id u64) []PathTrust {
 index:=store.store_index(id) or { return []PathTrust{} };return store.stores[index].trusted.clone()
}
