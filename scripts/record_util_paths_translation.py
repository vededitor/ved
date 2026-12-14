#!/usr/bin/env python3
"""Record rank68 against the exact pinned source; coverage is not behavioral equivalence."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations
ROOT=Path(__file__).resolve().parents[1]
SOURCE='crates/util/src/paths.rs'
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SHA='f7ba910428c32de4eb4c16d05ccfc353e4d8d6d0e520578eaa6aabe7d343b779'
LINE_SYMBOLS={246:['sanitized_new'],254:['sanitized_unchecked_new'],259:['sanitized_from_arc'],280:['sanitized_new_arc'],284:['sanitized_cast_arc'],289:['sanitized_cast_arc_ref'],294:['sanitized_starts_with'],298:['sanitized_as_path'],302:['sanitized_file_name'],306:['sanitized_extension'],310:['sanitized_join'],314:['sanitized_parent'],318:['sanitized_strip_prefix'],322:['sanitized_to_str'],326:['sanitized_to_path_buf'],332:['sanitized_debug','debug_os_string'],338:['sanitized_display','lossy_os'],344:['sanitized_into_arc'],352:['sanitized_into_path_buf'],358:['sanitized_as_ref'],370:['remote_path_new'],374:['remote_path_from_str'],378:['remote_path_style'],382:['remote_path_to_proto'],388:['remote_path_display'],400:['normalize_error_message'],528:['position_from_path'],537:['parse_position','capture_position_suffix','paren_position','choose_capture','digit_end','parse_u32','replace_file_name','trim_unicode','position_from_capture','position_from_fallback','position_fallback_with_column'],725:['position_map_path'],736:['position_to_string'],750:['parse_path_with_position','canonicalize_position_path','append_children'],807:['matcher_debug'],816:['matcher_equal'],824:['matcher_new','compile_glob'],839:['matcher_new_lenient','compile_glob'],873:['matcher_from_globs','relative_path'],899:['matcher_sources'],903:['matcher_is_match','glob_set_is_match'],922:['matcher_is_match_std_path','glob_set_is_match'],934:['matcher_default'],943:['compare_numeric_segments','fits_u128','significant_start'],1032:['natural_sort','compare_numeric_segments'],1102:['compare_lowercase','lowercase_text'],1171:['case_group_key'],1209:['compare_rel_paths_by','compare_rel_component'],1320:['compare_paths','compare_std_component'],1390:['wsl_path_from_path'],1442:['url_to_file_path_ext'],1449:['url_to_file_path_ext'],1478:['file_url_segments_to_pathbuf_posix','percent_decode'],1514:['file_url_segments_to_pathbuf_windows','percent_decode']}
DERIVES = [
    dict(source_line=241, rust_name='Eq/PartialEq/Hash/Ord/PartialOrd for SanitizedPath',
         v_symbols=['sanitized_equal', 'sanitized_compare', 'sanitized_partial_compare', 'sanitized_hash'],
         lowering='Component equality and exact std-path ordering/hash leaf contracts with a unique mutable hasher.'),
    dict(source_line=363, rust_name='Debug/Clone for RemotePathBuf',
         v_symbols=['remote_path_debug', 'clone_remote_path'],
         lowering='Compact Rust field names/order, Unicode string Debug, deep owned clone.'),
    dict(source_line=393, rust_name='Debug/PartialEq for NormalizeError',
         v_symbols=['normalize_error_debug', 'normalize_error_equal'],
         lowering='Unit-struct Debug spelling and equality.'),
    dict(source_line=519, rust_name='Debug/Clone/PartialEq/Eq/Serialize/Deserialize/Hash for PathWithPosition',
         v_symbols=['position_debug', 'clone_position', 'position_equal', 'position_serialize', 'position_deserialize', 'reject_duplicate_position_fields', 'validate_position_integer_token', 'position_hash', 'option_u32_debug'],
         lowering='Compact Rust field names/order and option Debug, deep owned clone, component equality, strict JSON schema/null options/duplicate and integer errors, source hash-field order.'),
    dict(source_line=799, rust_name='Clone for PathMatcher',
         v_symbols=['clone_matcher'],
         lowering='Independent source strings and retained native service/set Arc owners.'),
    dict(source_line=1137, rust_name='Copy/Clone/Debug/Default/PartialEq/Eq for SortOrder',
         v_symbols=['sort_order_debug', 'sort_order_default'],
         lowering='V Copy enum value semantics preserve Clone/PartialEq/Eq; explicit Rust Debug/default variant helpers.'),
    dict(source_line=1160, rust_name='Copy/Clone/Debug/Default/PartialEq/Eq for SortMode',
         v_symbols=['sort_mode_debug', 'sort_mode_default'],
         lowering='V Copy enum value semantics preserve Clone/PartialEq/Eq; explicit Rust Debug/default variant helpers.'),
    dict(source_line=1379, rust_name='Debug/Clone/PartialEq/Eq for WslPath',
         v_symbols=['wsl_path_debug', 'clone_wsl_path', 'wsl_path_equal'],
         lowering='Compact Rust field names/order, exact OsString Debug/equality, deep owned clone.'),
]
def symbols(f):return LINE_SYMBOLS.get(f['source_line'],[f['rust_name']])
def write(name,data):(repo_path(ROOT, Path("docs") / (name))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')
def main(source):
 raw=source.read_bytes();assert hashlib.sha256(raw).hexdigest()==SHA
 inv=inventory(source,include_production_suffix=True,include_const_fns=True,classify_nested_test_cfg=True,include_qualified_fns=True);inv['file']=SOURCE
 assert len(inv['functions'])==74 and sum(bool(f.get('declaration_only')) for f in inv['functions'])==6 and len(inv['comments'])==294
 assert inv['production_sections']==[{'start_line':1,'end_line':1604}]
 write('util_paths_source_inventory.json',inv)
 found=declarations('utilpaths');functions=[]
 for item in DERIVES:
  for symbol in item['v_symbols']:assert symbol in found,(item,symbol)
 for f in inv['functions']:
  syms=symbols(f)
  for sym in syms:assert sym in found,(f,sym)
  entry={k:f[k] for k in ['source_line','end_line','rust_owner','rust_name']};entry.update(status='translated',v_symbols=syms,v_files=sorted({found[s] for s in syms}))
  if f.get('declaration_only'):entry['declaration_only']=True;entry['lowering']='Extension-trait declaration becomes an ordinary V function with an explicit borrowed receiver and typed service arguments.'
  functions.append(entry)
 comments=[];out=['// SPDX-License-Identifier: Apache-2.0','// Exact source comment ledger; V algorithm commentary lives beside the translated bodies.','module utilpaths','']
 for i,c in enumerate(inv['comments'],1):
  marker=f"paths.rs:L{c['line']}:C{i:04d}";out+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+[''];comments.append(dict(source_line=c['line'],marker=marker,text=c['text'],v_file='utilpaths/source_comments.v'))
 (ROOT/'modules/foundation/utilpaths/source_comments.v').write_text('\n'.join(out).rstrip()+'\n')
 write('util_paths_comment_preservation.json',dict(source=SOURCE,source_commit=COMMIT,comments=comments))
 masked,_=mask_rust(''.join(raw.decode().splitlines(keepends=True)[:1604]));macros=[];closures=[]
 def owner(line):
  owners=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
  return min(owners,key=lambda f:f['end_line']-f['source_line']) if owners else None
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1;f=owner(line);assert f,(line,m[1]);macros.append(dict(source_line=line,rust_name=m[1]+'!',status='translated',v_symbols=symbols(f)))
 assert len(macros)==25
 for m in re.finditer(r'(?<!\|)\|[^|;{}\n]*\|(?!\|)',masked):
  if not re.search(r'(?:[=(,]|\bmove)\s*$',masked[:m.start()]):continue
  line=masked[:m.start()].count('\n')+1;f=owner(line)
  if f:closures.append(dict(source_line=line,rust_owner=f['rust_owner'],rust_name=f['rust_name'],v_symbols=symbols(f),lowering='Named helper, branch/loop, borrowed typed callback, or consuming path mapping; service owner retained.'))
 write('util_paths_translation_map.json',dict(source=SOURCE,source_commit=COMMIT,module='utilpaths',scope='All68production bodies and6extension-trait interface declarations in lines1–1604; trailing inline tests1605–3716 excluded.',production_function_bodies=68,production_declarations=6,functions=functions,macros=macros,closures=closures,derives=DERIVES,ownership_adaptations={'PathBuf/String':'Inferred owning aggregates; consuming constructors, mapping and to_proto; independent clone for exported fields.','Arc<Path>/Arc<SanitizedPath>':'Real sync.arc owners. Unchanged consuming casts/from_arc retain allocation; changed paths allocate separately.','Returned borrowed projections':'Borrowed inputs and owning path/string snapshots to avoid measured imported returned-borrow gaps. Owning options become choice aggregates.','OnceLock home':'Context-scoped shared Arc cache protected by sync.Mutex; cloned contexts share lazy initialization.','Glob/GlobSet':'Typed native service, pattern and set owners; atomically counted leases release once, including earlier patterns on errors.'}))
 write('util_paths_upstream.json',dict(repository='https://github.com/zed-industries/zed',commit=COMMIT,path=SOURCE,rank=68,rank_file='top 200.txt',url=f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',blob_sha='5382f051797747c7d57dd47f953af4160c45f69a',sha256=SHA,source_bytes=len(raw),source_lines=3716,license='Apache-2.0',license_source='crates/util/Cargo.toml',production_sections=inv['production_sections'],excluded_inline_test_modules=inv['excluded_inline_test_modules'],supplementary_sources=[{'path':'crates/path/src/path.rs','blob_sha':'721952ef92ec9397475d3136f5c17f7ff3d16dd9','purpose':'PathStyle and byte validation'},{'path':'crates/path/src/rel_path.rs','blob_sha':'92b531d4a4469550ec1bbcb1bc22d772a653a8be','purpose':'RelPath normalization/prefix/suffix'},{'path':'crates/path/src/windows_prefix.rs','blob_sha':'b59531e4cf42c602434b31dd6afffb991cfae9fa','purpose':'Windows parsed-prefix and separator contracts adapted from std315ecf4a9'}]))
 print(f'utilpaths: {len(functions)} entries, {len(comments)} comments, {len(macros)} macros, {len(closures)} closures recorded')
if __name__=='__main__':main(Path(sys.argv[1]) if len(sys.argv)>1 else ROOT.parent/'upstream'/SOURCE)
