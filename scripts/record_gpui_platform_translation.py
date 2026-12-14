#!/usr/bin/env python3
"""Record the exact rank-61 production functions, comments, and language features."""
from repository_layout import repo_path
from pathlib import Path
import hashlib,json,re,sys
from source_inventory import inventory,mask_rust
from check_translation import declarations
ROOT=Path(__file__).resolve().parents[1]
COMMIT='1ee5d079e0c70319134f3579db345be210b808bb'
SOURCE='crates/gpui/src/platform.rs'
SHA256='b5b96bdf1a6a8d9b0180de52ce2a495e7a5cf0beb9a8147321e3582a70e3f736'

def write(name,value):
 (repo_path(ROOT, Path("docs") / ('gpui_platform_'+name+'.json'))).write_text(json.dumps(value,indent=2,ensure_ascii=False)+'\n')

def snake(s):return re.sub(r'([a-z0-9])([A-Z])',r'\1_\2',s).lower()

def symbols(item):
 owner,name,line=item['rust_owner'],item['rust_name'],item['source_line']
 if item['test_only']:return []
 if owner.startswith('pub trait '):
  trait=re.match(r'pub trait (\w+)',owner)[1]
  if item.get('declaration_only'):return [trait+'.'+name]
  if trait=='InputHandler':return ['default_input_paste'] if name=='paste' else ['InputHandlerDefaults.'+name]
  return ['default_'+snake(trait)+'_'+name]
 if owner=='free':return [name]
 if owner=='impl GraphicalEnvironment':
  if name=='detect':return ['detect_windows_environment' if line<290 else 'detect_other_environment' if line<310 else 'detect_graphical_environment']
  return {'apply_to':['apply_graphical_environment'],'desktop_environment':['GraphicalEnvironment.desktop_environment'],'guess_compositor':['environment_compositor']}[name]
 if owner=='impl ActivityGuard':return ['activity_guard' if name=='new' else 'activity_guard_noop']
 if owner=='impl DisplayId':return ['display_id']
 if owner=='impl From<u64> for DisplayId':return ['display_id']
 if owner=='impl From<DisplayId> for u64':return ['DisplayId.raw']
 if owner=='impl Debug for DisplayId':return ['DisplayId.str']
 if owner=='impl Default for WindowControls':return ['default_window_controls']
 if owner=='impl WindowButtonLayout':return [{'linux_default':'linux_default_button_layout','parse':'parse_button_layout','parse_side':'parse_button_side'}[name]]
 if owner=='impl Tiling':return ['tiled' if name=='tiled' else 'Tiling.is_tiled']
 if owner in ['impl Default for PlatformFrameSignal','impl PlatformFrameSignal']:
  return [{'default':'new_frame_signal','new':'new_frame_signal','capture':'capture_frame_signal','record':'record_frame_signal','take':'take_frame_signal'}[name]]
 if owner=='impl NoopTextSystem':return ['new_noop_text_system']
 if owner=='impl PlatformTextSystem for NoopTextSystem':return ['NoopTextSystem.'+name]
 if owner=='impl AtlasKey':return ['atlas_texture_kind']
 if owner.startswith('impl From<Render'):
  return ['atlas_glyph_key' if 'RenderGlyph' in owner else 'atlas_svg_key' if 'RenderSvg' in owner else 'atlas_image_key']
 if 'AtlasState<Backend>' in owner:
  return [{'new':'new_atlas_state','default':'default_atlas_state','contains':'atlas_contains','clear':'clear_atlas','get_or_insert_with':'atlas_get_or_insert','remove':'atlas_remove'}[name]]
 if owner=='impl AtlasBackend for HeadlessAtlasBackend':return ['HeadlessAtlasBackend.'+name]
 if owner=='impl PlatformAtlas for HeadlessAtlas':return [{'get_or_insert_with':'headless_get_or_insert','remove':'headless_remove','contains':'headless_contains'}[name]]
 if 'AtlasTextureList<T>' in owner:return [{'default':'new_texture_list','index':'texture_at','drain':'drain_textures','iter_mut':'for_each_texture_mut'}[name]]
 if owner=='impl From<etagere::AllocId> for TileId':return ['tile_id_from_alloc']
 if owner=='impl From<TileId> for etagere::AllocId':return ['tile_id_to_alloc']
 if owner=='impl PlatformInputHandler':
  return [{'new':'new_platform_input_handler','with_focus':'platform_input_with_focus','compute_ime_candidate_bounds':'compute_ime_candidate_bounds'}.get(name,'PlatformInputHandler.'+name)]
 if owner=='impl Default for WindowBounds':return ['default_window_bounds']
 if owner=='impl WindowBounds':return ['centered_window_bounds' if name=='centered' else 'WindowBounds.get_bounds']
 if owner=='impl Default for WindowOptions':return ['default_window_options']
 if owner=='impl PromptButton':return [{'new':'prompt_button','ok':'ok_button','cancel':'cancel_button','is_cancel':'PromptButton.is_cancel','label':'PromptButton.label'}[name]]
 if owner=='impl From<&str> for PromptButton':return ['prompt_button_from_string']
 if owner=='impl std::fmt::Display for ClipboardReadError':return ['ClipboardReadError.msg']
 if owner=='impl ClipboardItem':return [{'new_string':'clipboard_string','new_string_with_metadata':'clipboard_string_with_metadata','new_string_with_json_metadata':'clipboard_string_with_json','new_image':'clipboard_image','text':'clipboard_text','metadata':'copy_clipboard_metadata','entries':'copy_clipboard_entries','into_entries':'clipboard_into_entries'}[name]]
 if owner.startswith('impl From<') and 'ClipboardEntry' in owner:
  if owner.endswith('for ClipboardItem'):return ['clipboard_from_entry']
  return ['clipboard_entry_string' if '<ClipboardString>' in owner else 'clipboard_entry_text' if '<String>' in owner else 'clipboard_entry_image']
 if owner=='impl From<String> for ClipboardItem':return ['clipboard_string']
 if owner=='impl From<Image> for ClipboardItem':return ['clipboard_owned_image']
 if owner=='impl ImageFormat':return [{'mime_type':'ImageFormat.mime_type','extension':'ImageFormat.extension','from_mime_type':'image_format_from_mime_type','from_mime_type_alias':'image_format_from_mime_alias'}[name]]
 if owner=='impl Hash for Image':return ['hash_image_into']
 if owner=='impl Image':return [{'empty':'empty_image','from_bytes':'image_from_bytes','id':'Image.image_id','use_render_image':'use_render_image','get_render_image':'get_render_image','remove_asset':'remove_image_asset','to_image_data':'image_to_data','format':'Image.image_format','bytes':'copy_image_bytes'}[name]]
 if owner=='impl ClipboardString':return [{'new':'new_clipboard_string','with_json_metadata':'clipboard_string_with_json_metadata','text':'copy_clipboard_string_text','into_text':'clipboard_string_into_text','metadata_json':'clipboard_metadata_json','text_hash':'clipboard_text_hash'}[name]]
 if owner=='impl From<String> for ClipboardString':return ['new_clipboard_string']
 return [owner.removeprefix('impl ')+'.'+name]

def record(path):
 raw=path.read_bytes();text=raw.decode();assert hashlib.sha256(raw).hexdigest()==SHA256
 inv=inventory(path,True,True,True,True);inv['file']=SOURCE
 for item in inv['functions']:
  if any(parent['test_only'] and parent['source_line']<=item['source_line']<=parent['end_line'] for parent in inv['functions']):item['test_only']=True
 assert len(inv['comments'])==897 and len(inv['functions'])==401
 assert sum(x['test_only'] for x in inv['functions'])==4
 found=declarations('gpuiplatform')
 mapped=[]
 for item in inv['functions']:
  entry={k:item[k] for k in ['source_line','end_line','rust_owner','rust_name']}
  if item['test_only']:entry.update(status='excluded_test',reason='Inline/test-only helper, including inherited cfg(test) on nested format_side.')
  else:
   names=symbols(item)
   for name in names:assert name in found,(item['source_line'],name)
   entry.update(status='translated',v_symbols=names,v_files=sorted({found[n] for n in names}))
   if item.get('declaration_only'):entry.update(declaration_only=True,mapping_kind='typed_native_contract')
   if item['rust_owner']=='impl ClipboardItem' and item['rust_name'] in ['metadata','entries'] or item['rust_owner']=='impl ClipboardString' and item['rust_name']=='text' or item['rust_owner']=='impl Image' and item['rust_name']=='bytes' or item['rust_owner']=='impl PromptButton' and item['rust_name']=='label':
    entry.update(mapping_kind='owned_snapshot_read',lowering='Explicit independent snapshot instead of an escaping interior reference; callers can also directly borrow the owning value for scoped inspection. The pinned compiler does not preserve live loans through returned interior getters.')
   if 'AtlasTextureList<T>' in item['rust_owner'] and item['rust_name'] in ['index','iter_mut']:
    entry.update(mapping_kind='scoped_visitor',lowering='Scoped typed reader/visitor returns no escaping reference; index and forward/reverse visit order retain the source decisions.')

  mapped.append(entry)
 write('source_inventory',inv)
 ledger=['// SPDX-License-Identifier: Apache-2.0','// Complete pinned source comment ledger. Source terminology is retained for traceability.','module gpuiplatform',''];comments=[]
 for index,c in enumerate(inv['comments'],1):
  marker=f"platform.rs:L{c['line']}:C{index:04d}"
  ledger+=['// '+marker]+['// '+line for line in c['text'].splitlines()]+['']
  comments.append(dict(source_line=c['line'],marker=marker,text=c['text'],v_file='gpuiplatform/source_comments.v'))
 (ROOT/'modules/gpui/gpuiplatform/source_comments.v').write_text('\n'.join(ledger).rstrip()+'\n')
 write('comment_preservation',dict(source=SOURCE,source_commit=COMMIT,comments=comments))
 production=''.join(line if any(p['start_line']<=n<=p['end_line'] for p in inv['production_sections']) else '\n' for n,line in enumerate(text.splitlines(keepends=True),1))
 masked,_=mask_rust(production)
 def owner(line):
  values=[f for f in inv['functions'] if f['source_line']<=line<=f['end_line']]
  return min(values,key=lambda f:f['end_line']-f['source_line']) if values else None
 def excluded(line):return any(f['test_only'] and f['source_line']<=line<=f['end_line'] for f in inv['functions'])
 def link(line,**kwargs):
  f=owner(line)
  if f:names=symbols(f)
  else:names=['display_changes_contains' if line<200 else 'windowing_modes_contains']
  return dict(source_line=line,status='translated',v_symbols=names,v_files=sorted({found[n] for n in names}),**kwargs)
 macros=[];excluded_macros=[]
 for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
  line=masked[:m.start()].count('\n')+1
  if excluded(line):excluded_macros.append(dict(source_line=line,rust_name=m[1]+'!',status='excluded_test'));continue
  record=link(line,rust_name=m[1]+'!')
  if m[1]=='profiling::scope':record['v_symbols'].append('profile_atlas_new_tile')
  macros.append(record)
 closures=[];closing=set()
 for m in re.finditer(r'\|',masked):
  start=m.start()
  if start in closing or start>0 and masked[start-1]=='|':continue
  if not re.search(r'(?:\b(?:async\s+)?move\s*|[(,=:]\s*|\breturn\s*|=>\s*)$',masked[max(0,start-120):start]):continue
  end=masked.find('|',start+1)
  if end<0 or re.search(r'[;{}]',masked[start+1:end]):continue
  closing.add(end);line=masked[:start].count('\n')+1
  if not excluded(line):closures.append(link(line,source_parameters=production[start:end+1],lowering='Typed callback, generic borrowed query, scoped loop, or synchronous weak-context update in the mapped body.'))
 types={}
 for p in (ROOT/'modules/gpui/gpuiplatform').glob('*.v'):
  for m in re.finditer(r'^(?:pub\s+)?(?:struct|enum|type|interface)\s+(\w+)',p.read_text(),re.M):types[m[1]]=str(p.relative_to(ROOT))
 aliases={'UTF16Selection':'Utf16Selection'}
 derives=[]
 for m in re.finditer(r'#\[\s*derive\s*\(([^)]*)\)\]',masked):
  line=masked[:m.start()].count('\n')+1
  if excluded(line):continue
  typ=re.search(r'\b(?:struct|enum)\s+(\w+)',masked[m.end():])[1];vtype=aliases.get(typ,typ)
  names=[vtype+'{}'];files=[types[vtype]]
  if typ=='CursorStyle':names=['cursor_styles','cursor_style_to_json','cursor_style_from_json','cursor_style_json_schema'];files=[found[n] for n in names]
  elif typ=='HeadlessAtlas':names=['new_headless_atlas'];files=[found[n] for n in names]
  elif typ=='ClipboardItem':names=['clone_clipboard_item'];files=[found[n] for n in names]
  elif typ=='ClipboardString':names=['clone_clipboard_string'];files=[found[n] for n in names]
  elif typ=='ClipboardEntry':names=['clone_clipboard_entry'];files=[found[n] for n in names]
  elif typ=='Image':names=['clone_image','hash_image_into'];files=[found[n] for n in names]
  elif typ=='AtlasKey':names=['clone_atlas_key','atlas_texture_kind'];files=[found[n] for n in names]
  derives.append(dict(source_line=line,rust_type=typ,rust_traits=[x.strip() for x in m[1].split(',') if x.strip()],v_types=[vtype],v_symbols=names,v_files=sorted(set(files)),status='translated',mapping_kind='builtin',lowering='V structural equality/debug and scalar copying, explicit field defaults, IClone for owning value clones; explicit functions where custom clone/hash/serde/iteration behavior is required.'))
 assert (len(macros),len(excluded_macros),len(closures),len(derives))==(21,2,32,57)
 write('translation_map',dict(source=SOURCE,source_commit=COMMIT,module='gpuiplatform',scope='All 261 production bodies and 136 native contract declarations; four guarded helpers and all inline Rust test modules excluded.',functions=mapped,macros=macros,excluded_macros=excluded_macros,closures=closures,derives=derives,async_blocks=[],ownership_adaptations={
  'Rc/Arc platform resources':'SharedService and NativeLease retain real Arc storage and final Drop; input contexts use real Weak captures.',
  'Owned values and FnOnce':'Owning V aggregates, consuming functions, explicit clones, and Owned/Drop guards; by-reference reads and exclusive mut updates.',
  'Borrowed interior getters':'Callers borrow owning values directly; scoped readers return no escaping value; named copy_* helpers return independent owners because the pinned compiler does not preserve live loans through returned interior views.',
  'Task/oneshot':'Typed Task values preserve ready/error/pending distinction and owning native continuation leases.',
  'AtlasTextureList iter_mut/drain':'Scoped forward/reverse mutable visitation and consuming drain, using zero-or-one owning slots.',
  'Native image codecs':'Typed codec interfaces; local orientation, BGRA conversion, frame filtering, error contexts and asset ownership remain V.'}))
 supplemental=[]
 for p,purpose in [('crates/gpui/Cargo.toml','Apache-2.0 licensing'),('crates/gpui/src/asset_cache.rs','FxBuildHasher image identifier'),('crates/gpui/src/text_system.rs','RenderGlyphParams identity and text metrics'),('crates/gpui/src/svg_renderer.rs','RenderSvgParams identity'),('crates/gpui/src/assets.rs','RenderImageParams identity'),('Cargo.lock','rustc-hash 2.1.3 and seahash 4.1.0 dependencies')]:
  candidate=path.parents[3]/p
  if candidate.exists():
   data=candidate.read_bytes();supplemental.append(dict(path=p,commit=COMMIT,sha256=hashlib.sha256(data).hexdigest(),purpose=purpose))
 write('upstream',dict(rank=61,repository='https://github.com/zed-industries/zed',commit=COMMIT,path=SOURCE,url=f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}',sha256=SHA256,blob_sha=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),bytes=len(raw),lines=len(raw.splitlines()),production_sections=inv['production_sections'],production_lines=inv['production_lines'],production_bytes=inv['production_bytes'],production_functions=261,production_function_entries=397,production_declarations=136,production_comments=897,production_macros=21,excluded_test_helpers=4,excluded_inline_test_modules=inv['excluded_inline_test_modules'],license='Apache-2.0',supplemental_sources=supplemental))
 print('gpuiplatform: 261 bodies, 136 declarations, 897 comments, 21 macros, 32 closures, 57 derives')
if __name__=='__main__':
 if len(sys.argv)!=2:raise SystemExit('usage: record_gpui_platform_translation.py PATH_TO_PINNED_platform.rs')
 record(Path(sys.argv[1]))
