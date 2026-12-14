// vtest vflags: -ownership
module kerneloptions
import sync.arc

struct Store {values []KernelSpecification selected string recommended []string}
fn (store &Store) specifications(_ u64) []KernelSpecification {mut values:=[]KernelSpecification{};for i in 0..store.values.len {values<<store.values[i].clone()};return values}
fn (store &Store) selected_kernel(_ u64) ?KernelSpecification {for i in 0..store.values.len {if store.values[i].key==store.selected {return store.values[i].clone()}};return none}
fn (store &Store) is_recommended_kernel(_ u64,spec &KernelSpecification) bool {return spec.key in store.recommended}
fn (store &Store) active_kernelspec(id u64) ?KernelSpecification {return store.selected_kernel(id)}
fn (_ &Store) ensure_kernelspecs() ! {}
struct TestEvents {mut: notified int dismissed int urls []string}
fn (mut events TestEvents) notify() {events.notified++}
fn (mut events TestEvents) dismiss() {events.dismissed++}
fn (mut events TestEvents) open_url(url string) {events.urls<<url}
fn sample_spec(key string,kind KernelKind,installed bool) KernelSpecification {return KernelSpecification{key:key.clone(),kind:kind,name:key,path:'/env/${key}',has_ipykernel:installed}}
fn test_selected_wins_and_python_sort_and_group_order() {
 store:=Store{values:[sample_spec('z',.python_env,true),sample_spec('a',.python_env,false),sample_spec('b',.python_env,true),sample_spec('remote',.ssh_remote,true),sample_spec('jupyter',.jupyter,true),sample_spec('wsl',.wsl_remote,true)],selected:'a',recommended:['z','b']}
 entries:=build_grouped_entries(&store,1)
 assert entries.len==12
 assert entries[0].header==?string('Recommended')
 assert entries[1].spec.key=='a' && entries[1].is_recommended
 assert entries[2].header==?string('Python Environments')
 assert entries[3].spec.key=='b'
 assert entries[4].spec.key=='z'
 assert entries[5].spec.key=='a'
 assert entries[6].header==?string('Jupyter Kernels')
 assert entries[8].header==?string('WSL Kernels')
 assert entries[10].header==?string('Remote Servers')
}
fn test_filter_retains_only_nonempty_headers_and_resets_selection() {
 entries:=[section('Python'),kernel_entry(sample_spec('Alpha',.python_env,true),true),kernel_entry(sample_spec('Beta',.python_env,false),false),section('Remote'),kernel_entry(sample_spec('Alphabet',.ssh_remote,true),false)]
 mut delegate:=new_delegate(entries,none,NoSelectionHandler{})
 task:=delegate.update_matches('ALPHA'.to_owned())
 assert task.ready
 assert delegate.match_count()==4
 assert delegate.selected_index()==1
 assert delegate.separators_after_indices()==[1]
 assert (delegate.render_match(1,true) or {panic('row')}).title=='Alpha'
 _=delegate.update_matches('missing'.to_owned())
 assert delegate.match_count()==0 && delegate.selected_index()==0
 _=delegate.update_matches('')
 assert delegate.match_count()==5
}
fn test_header_navigation_and_confirmation() {
 mut delegate:=new_delegate([section('A'),kernel_entry(sample_spec('one',.jupyter,true),false),section('B'),kernel_entry(sample_spec('two',.jupyter,true),false),section('empty')],none,NoSelectionHandler{})
 mut events:=TestEvents{}
 delegate.set_selected_index(2,mut events)
 assert delegate.selected_index()==3
 delegate.set_selected_index(4,mut events)
 assert delegate.selected_index()==3
 assert events.notified==2
 delegate.confirm(false,mut events)
 assert events.dismissed==1
 delegate.set_selected_index(50,mut events)
 delegate.confirm(false,mut events)
 assert events.dismissed==1
 footer:=delegate.render_footer();footer.click(mut events)
 assert events.urls==[kernel_docs_url]
}
fn test_render_kind_subtitle_disabled_and_selected_properties() {
 python:=KernelSpecification{key:'p',kind:.python_env,name:'python',path:'/venv',environment_kind:'venv',has_ipykernel:false}
 mut delegate:=new_delegate([section('Python'),kernel_entry(python.clone(),true)],python,NoSelectionHandler{})
 header:=delegate.render_match(0,false) or {panic('header')}
 assert !header.selectable && header.spacing=='dense' && header.title_weight=='semibold'
 item:=delegate.render_match(1,true) or {panic('item')}
 assert item.subtitle==?string('venv – /venv')
 assert item.opacity==0.5 && item.missing_ipykernel && item.checked && item.recommended
 assert delegate.render_match(-1,false)==none
 assert delegate.render_match(2,false)==none
 placeholder:=placeholder_text();assert *placeholder.get()=='Select a kernel...'
}
struct Payload {key string}
fn (payload &Payload) identity() string {return payload.key.clone()}
fn retained_payload() arc.Weak[KernelPayload] {
 mut payload:=arc.new(KernelPayload(Payload{key:'native'}))
 weak:=payload.downgrade()
 spec:=KernelSpecification{key:'a',kind:.jupyter,name:'native',payload:payload.clone()}
 mut delegate:=new_delegate([kernel_entry(spec, false)],none,NoSelectionHandler{})
 payload.drop()
 if mut retained:=weak.upgrade() {retained.drop()}else{assert false}
 _=delegate.update_matches('nothing')
 if mut retained:=weak.upgrade() {retained.drop()}else{assert false}
 return weak
}
fn test_kernel_payload_sharing_retains_native_owner() {weak:=retained_payload();assert weak.upgrade()==none}
