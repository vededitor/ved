#!/usr/bin/env python3
"""Record exact rank-62 production scope and its V ownership/state-machine lowering."""
from repository_layout import repo_path
from pathlib import Path
import hashlib, json, re, sys
from source_inventory import inventory, mask_rust
from check_translation import declarations
ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/fs/src/fs.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
SHA256 = 'd838a38d1ae3132d520260379d262ab1eac53ea829757012bcf69d42b4dc5395'
def write(name,value):
    (repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')
SIMPLE={'create_dir','create_file','create_file_with','extract_tar_file','open_sync','open_handle','load','load_bytes','is_file','is_dir','is_symlink','read_link','watch'}
MUTATION={'create_symlink','copy_file','rename','remove_dir','remove_file'}
def symbols_for(f):
    n,o,line=f['rust_name'],f['rust_owner'],f['source_line']
    if o.startswith('pub trait Watcher') or o=='impl Watcher for RealWatcher':return ['watcher_'+n]
    if o.startswith('pub trait FileHandle'):return ['current_path']
    if o.startswith('pub trait Fs'):
        if n=='load':return ['default_load','advance_simple','accept_simple']
        if n in {'start_native_watcher','record_watcher_diagnostics'}:return ['default_'+n]
        return [n]
    special={98:['path_event_into_path'],255:['trashed_entry_from_item'],265:['into_trash_item'],293:['restore_error_from_native','restore_error_message'],309:['global'],314:['set_global'],362:['new_file_lock'],370:['file_lock_debug'],422:['new_job_tracker','broadcast','send_job_event'],435:['update_job_tracker','broadcast'],449:['drop_job_tracker','broadcast'],487:['mtime_from_proto'],493:['mtime_to_proto'],501:['trash_id_from_proto'],505:['trash_id_to_proto'],528:['current_path','unix_current_path'],548:['current_path','linux_fd_path','linux_current_path','unix_current_path'],563:['current_path','unix_current_path'],584:['current_path','windows_current_path_size','windows_current_path_buffer'],624:['new_real_fs'],644:['advance_lock','accept_lock'],660:['advance_lock','accept_lock'],687:['advance_canonicalize','accept_canonicalize','canonical_rebase'],729:['advance_rename','accept_rename','path_to_c_string'],756:['advance_rename','accept_rename'],797:['advance_directory','accept_directory'],828:['advance_directory','accept_directory'],3985:['advance_metadata','accept_metadata'],4014:['advance_write','accept_write']}
    if line in special:return special[line]
    if o=='impl Fs for RealFs':
        symbols=[n]
        if n in SIMPLE:symbols+=['advance_simple','accept_simple']
        if n in MUTATION:symbols+=['advance_mutation','accept_mutation']
        if n=='rename':symbols+=['advance_rename','accept_rename','rename_parent']
        if n in {'lock_file','try_lock_file'}:symbols+=['advance_lock','accept_lock']
        if n in {'trash','restore'}:symbols+=['advance_trash','accept_trash','restore_entry' if n=='restore' else 'insert_trash']
        if n in {'atomic_write','save','write'}:symbols+=['advance_write','accept_write','atomic_parent','atomic_create_temp'] if n=='atomic_write' else ['advance_write','accept_write','write_parent','write_parent_error_context']
        if n=='save':symbols+=['chunks_with_line_ending']
        if n=='metadata':symbols+=['advance_metadata','accept_metadata','complete_metadata']
        if n=='canonicalize':symbols+=['advance_canonicalize','accept_canonicalize','canonical_rebase']
        if n=='read_dir':symbols+=['advance_directory','accept_directory','directory_next']
        if n in {'git_init','git_clone','git_config','git_command'}:symbols+=['advance_git','accept_git']
        if n=='git_init':symbols+=['git_init_branch','rust_trim']
        if n=='git_clone':symbols+=['progress_push','progress_flush','git_failure_message','new_job_tracker','drop_job_tracker','rust_trim']
        if n=='git_command':symbols+=['accept_git_timeout']
        if n=='is_case_sensitive':symbols+=['advance_case','accept_case','finish_case']
        if n=='original_path_for_trash_id':symbols+=['lookup_trash','original_path_from_entry']
        return symbols
    if n=='copy_recursive':return [n,'advance_recursive','advance_copy_recursive','copy_relative','remove_copy_directory']
    if n=='read_dir_items':return [n,'advance_recursive','read_recursive']
    if n=='read_recursive':return [n,'next_recursive_entry']
    return [n]
def record(path):
    raw=path.read_bytes(); assert hashlib.sha256(raw).hexdigest()==SHA256
    inv=inventory(path,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True)
    inv['file']=SOURCE
    prod=[f for f in inv['functions'] if not f['test_only']]
    assert len(prod)==127 and sum(f.get('declaration_only',False) for f in prod)==42
    assert sum(f['test_only'] for f in inv['functions'])==125 and len(inv['comments'])==212
    assert inv['production_sections']==[{'start_line':1,'end_line':4037}]
    write('fs_source_inventory.json',inv)
    found=declarations('zedfs');functions=[]
    for f in inv['functions']:
        out={k:f[k] for k in ['source_line','end_line','rust_owner','rust_name']}
        out['status']='excluded_test' if f['test_only'] else 'translated'
        if f.get('declaration_only'):out['declaration_only']=True
        if f['test_only']:
            out.update(v_symbols=[],reason='Enclosing cfg(test)/test-support FakeFs or trait helper; documentary comments are preserved.')
        else:
            symbols=symbols_for(f)
            for symbol in symbols:assert symbol in found,(f['source_line'],symbol)
            out.update(v_symbols=symbols,v_files=sorted({found[s] for s in symbols}))
            if 'advance_' in ' '.join(symbols):out['continuation']='FsRequest operation selects the matching local stages; FsTask owns pending captures and propagates child results.'
        functions.append(out)
    comments=[];lines=['// SPDX-License-Identifier: GPL-3.0-or-later','// Exact pinned source comments, including comments in explicitly excluded test-support code.','module zedfs','']
    for i,c in enumerate(inv['comments'],1):
        marker=f"fs.rs:L{c['line']}:C{i:04d}"
        lines+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
        comments.append(dict(source_line=c['line'],marker=marker,text=c['text'],v_file='zedfs/source_comments.v'))
    (ROOT/'modules/storage/zedfs/source_comments.v').write_text('\n'.join(lines).rstrip()+'\n')
    write('fs_comment_preservation.json',dict(source=SOURCE,source_commit=COMMIT,comments=comments))
    masked,_=mask_rust(''.join(raw.decode().splitlines(keepends=True)[:4037]))
    macros=[];excluded=[]
    for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=masked[:m.start()].count('\n')+1
        owners=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
        owner=min(owners,key=lambda f:f['end_line']-f['source_line']) if owners else None
        item=dict(source_line=line,rust_name=m[1]+'!')
        if owner and owner['test_only']:item['status']='excluded_test';excluded.append(item)
        else:
            item.update(status='translated',v_symbols=symbols_for(owner) if owner else ['trash_id_from_proto','trash_id_to_proto','insert_trash','lookup_trash','remove_trash'])
            macros.append(item)
    assert len(macros)==43 and len(excluded)==54
    closures=[]
    for m in re.finditer(r'(?<!\|)\|[^|;{}\n]*\|(?!\|)',masked):
        line=masked[:m.start()].count('\n')+1
        owners=[f for f in prod if f['source_line']<=line<=f['end_line']]
        if not owners:continue
        owner=min(owners,key=lambda f:f['end_line']-f['source_line'])
        if not re.search(r'(?:[=(,]|\bmove)\s*$',masked[:m.start()]):continue
        closures.append(dict(source_line=line,rust_owner=owner['rust_owner'],rust_name=owner['rust_name'],v_symbols=symbols_for(owner),lowering='Local V branch, iterator or named continuation in this complete mapping; native/syscall closures carry an owning NativeRequest and NativeFuture.'))
    async_blocks=[]
    for m in re.finditer(r'\basync(?:\s+move)?\s*\{',masked):
        line=masked[:m.start()].count('\n')+1
        owners=[f for f in prod if f['source_line']<=line<=f['end_line']]
        if owners:
            owner=min(owners,key=lambda f:f['end_line']-f['source_line'])
            async_blocks.append(dict(source_line=line,rust_owner=owner['rust_owner'],rust_name=owner['rust_name'],v_symbols=symbols_for(owner),lowering='Owned local task continuation; native leaves carry the requested executor execution kind.'))
    write('fs_translation_map.json',dict(source=SOURCE,source_commit=COMMIT,module='zedfs',scope='All 85 production bodies and 42 interface declarations in lines 1–4037, including production after FakeFs and all native platform branches; 125 test/test-support helpers and trailing inline tests excluded.',production_function_bodies=85,production_declarations=42,functions=functions,macros=macros,excluded_macros=excluded,closures=closures,async_blocks=async_blocks,ownership_adaptations={
        'Arc<dyn Fs> / Arc<File>':'Explicitly cloned sync.arc owners; final native lease release callbacks and weak self reference.',
        'async futures':'Owned FsTask stack and NativeFuture cancellation ticket. Background/executor/blocking leaves are explicit request metadata; local retry, ordering and error behavior remains in V.',
        'Pin<&mut AsyncRead> / Archive':'Exclusive reader/archive lease consumed by the task; this strengthens the Rust borrowed lifetime into a task-owned adapter lease, with no clone API on AsyncReader/Archive.',
        'oneshot restore + thread':'Detached native restore continues after receiver/task cancellation; map removal occurs only after observed success.',
        'Mutex/subscribers/trash':'Shared V storage locks; SlotMap sentinel, LIFO free list and odd generation encoding.',
        'borrowed async inputs':'Path/bytes/Rope snapshots clone at task construction, avoiding escaping input borrows while preserving bytes and operation order.',
    }))
    supplement=[('crates/fs/Cargo.toml','75b65073d603edfa549bba8948404c449fc72d52','GPL-3.0-or-later license'),('crates/fs/src/git_clone_progress.rs','4adf8fe10e3131c03f136e46ddf4ac940855b363','progress parsing, Unicode trimming, failure message'),('crates/fs/src/fs_watcher.rs','339c76aa5d27d6cc8de55b0f5eb439287ac00d52','typed watcher adapter contracts'),('crates/text/src/text.rs','6718afdecb5266fcec91e42b74afff241d71e160','chunks_with_line_ending'),('crates/proto/src/proto.rs','f7c59fd5df1e90320c8b9a3c9049021bdb9fa43f','SystemTime/Timestamp conversions'),('Cargo.lock','1028f786e2082630b00c0dbc0f3baccb7ef7ec16','slotmap version 1.0.7')]
    write('fs_upstream.json',dict(repository='https://github.com/zed-industries/zed',commit=COMMIT,path=SOURCE,rank=62,rank_file='top 200.txt',url=f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',blob_sha='22c2280008a105e5282c56c1aba0ad4f18ffd9bc',sha256=SHA256,bytes=len(raw),lines=len(raw.splitlines()),production_sections=inv['production_sections'],production_lines=inv['production_lines'],production_bytes=inv['production_bytes'],production_functions=85,production_function_entries=127,production_declarations=42,production_comments=212,production_macro_invocations=43,excluded_macro_invocations=54,excluded_test_helpers=125,excluded_inline_test_modules=inv['excluded_inline_test_modules'],license='GPL-3.0-or-later',license_evidence=f'https://github.com/zed-industries/zed/blob/{COMMIT}/crates/fs/Cargo.toml',inventory_options=['--include-production-suffix','--include-const-fns','--classify-nested-test-cfg','--include-qualified-fns'],supplemental_sources=[dict(path=p,blob_sha=sha,purpose=why,url=f'https://github.com/zed-industries/zed/blob/{COMMIT}/{p}') for p,sha,why in supplement]+[dict(repository='https://github.com/orlp/slotmap',ref='v1.0.7',path='src/lib.rs',blob_sha='708a17875a1bfe9446d3575b076cedc917d206ec',purpose='KeyData FFI conversion'),dict(repository='https://github.com/orlp/slotmap',ref='v1.0.7',path='src/basic.rs',blob_sha='4811f571ae7b8ef8f37dacd3f8949daff358fc44',purpose='sentinel and LIFO generation reuse')]))
    print(f'zedfs: 85 bodies, 42 declarations, 125 excluded helpers, 212 comments, 43 production/54 excluded macros, {len(closures)} closure sites')
if __name__=='__main__':
    if len(sys.argv)!=2:raise SystemExit('usage: record_fs_translation.py PATH_TO_PINNED_fs.rs')
    record(Path(sys.argv[1]))
