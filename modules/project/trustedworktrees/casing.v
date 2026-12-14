module trustedworktrees

// Missing fs::Fs dependency. Both operations retain caller-owned paths; errors
// conservatively deny casing normalization. Implementations must not follow a
// symlink while performing is_symlink.
pub interface FileSystem {
 is_symlink(path &string) !bool
 canonicalize(path &string) !string
}
// Returns the on-disk spelling only for a case-only change on a local Windows
// drive. UNC shares, uncheckable components, symlinks and junctions are skipped.
pub fn on_disk_spelling(fs &FileSystem,path &string) ?string {
 normalized:=path.replace('\\','/')
 drive:=if normalized.starts_with('//?/') { normalized[4..].clone() } else { normalized.clone() }
 if drive.len<3 || drive[1]!=`:` || drive[2]!=`/` || !((drive[0]>=`A` && drive[0]<=`Z`) || (drive[0]>=`a` && drive[0]<=`z`)) { return none }
 mut ancestor:=if normalized.starts_with('//?/') { normalized[..7].clone() } else { normalized[..3].clone() }
 if fs.is_symlink(&ancestor) or { true } { return none }
 for part in drive[3..].split('/') {
  if part.len==0 { continue }
  if !ancestor.ends_with('/') { ancestor+='/' }
  ancestor+=part
  if fs.is_symlink(&ancestor) or { true } { return none }
 }
 canonical:=fs.canonicalize(path) or { return none }
 if canonical==*path || ascii_lower(&canonical)!=ascii_lower(path) { return none }
 return canonical
}
pub struct CasingResolution {
pub:
 store_id u64
 paths []string
}
pub struct RespelledPath implements IClone {
pub:
 original string
 canonical string
}
// Prepare the work before the external async executor takes ownership. Existing
// grants, remote stores and automatic trust bypass Windows casing resolution.
pub fn (store &TrustedWorktreesStore) prepare_casing_resolution(id u64,worktree_path &string) CasingResolution {
 index:=store.store_index(id) or { return CasingResolution{store_id:id} }
 state:=&store.stores[index]
 if !state.data.windows || state.data.host!='' || store.trust_all { return CasingResolution{store_id:id} }
 for grant in state.trusted {
  if grant.kind==.absolute_path && starts_with_path(worktree_path,&grant.path,true,false) { return CasingResolution{store_id:id} }
 }
 mut paths:=[]string{}
 for db in store.db {
  if db.host!='' { continue }
  for path in db.paths {
   if !starts_with_path(worktree_path,&path,true,false) && starts_with_ignoring_ascii_case(worktree_path,&path) { paths << path.clone() }
  }
 }
 return CasingResolution{store_id:id,paths:paths}
}
pub fn (job &CasingResolution) resolve(fs &FileSystem) []RespelledPath {
 mut resolved:=[]RespelledPath{}
 for path in job.paths { if canonical:=on_disk_spelling(fs,&path) { resolved << RespelledPath{original:path.clone(),canonical:canonical} } }
 return resolved
}
pub fn (mut store TrustedWorktreesStore) apply_casing_resolution(id u64,resolved []RespelledPath) {
 index:=store.store_index(id) or { return }
 for i in 0..store.db.len {
  if store.db[i].host!='' { continue }
  for path in resolved {
   // Skip the paths whose trust got cleared while the filesystem task ran.
   if path.original in store.db[i].paths {
    append_unique_string(mut store.db[i].paths,&path.canonical)
    append_unique_trust(mut store.stores[index].trusted,absolute_trust(path.canonical.clone()))
   }
  }
 }
}
// Synchronous adapter entry point; applications may schedule the three public
// prepare/resolve/apply stages separately without changing race semantics.
pub fn (mut store TrustedWorktreesStore) resolve_trusted_path_casing(id u64,worktree_path &string,fs &FileSystem) {
 job:=store.prepare_casing_resolution(id,worktree_path)
 resolved:=job.resolve(fs)
 store.apply_casing_resolution(id,resolved)
}
