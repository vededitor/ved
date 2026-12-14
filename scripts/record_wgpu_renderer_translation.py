#!/usr/bin/env python3
"""Record the pinned renderer's production functions, comments and captures."""
from repository_layout import repo_path
from pathlib import Path
import hashlib, json, re, sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites
ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/gpui_wgpu/src/wgpu_renderer.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
BLOB = 'a9b32890dc549fdea050b0902c634034cfb43a0a'
FUNCTIONS = {
50:['least_common_multiple'],88:['pod_bounds'],275:['WgpuRenderer.core'],282:['WgpuRenderer.core_mut'],
299:['new_renderer','context_instance','context_for_surface'],365:['new_renderer_from_canvas'],379:['new_renderer_from_surface'],
388:['surface_configuration','choose_surface_configuration','pick_alpha_mode'],488:['new_renderer_internal'],
530:['create_bind_group_layouts'],688:['create_instance_texture'],726:['create_pipelines','create_pipeline','shader_source'],
1001:['WgpuRenderer.update_drawable_size'],1028:['WgpuRenderer.set_subpixel_layout'],1035:['WgpuRenderer.update_transparency'],
1058:['WgpuRenderer.viewport_size'],1065:['WgpuRenderer.sprite_atlas'],1069:['WgpuRenderer.supports_dual_source_blending'],
1073:['WgpuRenderer.gpu_specs'],1085:['WgpuRenderer.max_texture_size'],1089:['WgpuRenderer.draw'],
1173:['new_renderer_core','initial_instance_data'],1306:['WgpuRendererCore.resources'],1310:['WgpuRendererCore.rebuild_pipelines'],
1325:['WgpuRendererCore.resources_mut'],1329:['WgpuRendererCore.render_frame','gamma_params_bytes'],
1369:['WgpuRendererCore.record_frame','WgpuRendererCore.record_batches','global_params_bytes'],1561:['WgpuRendererCore.ensure_depth_texture'],
1596:['WgpuRendererCore.write_instances'],1636:['WgpuRendererCore.create_texture_bind_group'],1660:['WgpuRendererCore.prepare_texture_bind_groups'],
1706:['WgpuRendererCore.draw_instances'],1724:['WgpuRendererCore.draw_sprites'],1752:['instance_bytes'],
1761:['WgpuRendererCore.instance_allocation_layout'],1782:['WgpuRendererCore.instance_allocation_bound'],
1790:['WgpuRendererCore.reserve_instance_data'],1800:['WgpuRendererCore.write_instance_data'],1838:['WgpuRendererCore.instance_binding_resource'],
1852:['WgpuRendererCore.write_instance_binding'],1876:['WgpuRendererCore.write_path_tiles'],1943:['write_instance_texture'],2028:['WgpuRendererCore.grow_instance_data'],
2072:['WgpuRenderer.unconfigure_surface'],2098:['WgpuRenderer.replace_surface'],2149:['WgpuRenderer.destroy'],2155:['WgpuRenderer.device_lost'],
2160:['WgpuRenderer.needs_redraw'],2174:['WgpuRenderer.recover'],2266:['HeadlessRenderTarget.size'],2290:['new_headless_renderer'],
2311:['WgpuHeadlessRenderer.ensure_render_target'],2353:['WgpuHeadlessRenderer.check_gpu_errors'],2368:['WgpuHeadlessRenderer.render'],
2382:['WgpuHeadlessRenderer.read_image','readback_layout','unpack_image'],2499:['WgpuHeadlessRenderer.render_scene_to_image'],
2508:['WgpuHeadlessRenderer.render_scene'],2512:['WgpuHeadlessRenderer.sprite_atlas'],2517:['instance_range'],2522:['create_surface'],
2544:['rendering_parameters','rendering_parameters_from_values','parse_f32'],
}
OWNERSHIP = ('Shared Rust Rc/Arc GPU handles are Resource wrappers around sync.arc.Arc; clones retain the same native allocation, and final Drop releases native ownership once. '
 'Borrowed arguments/receivers use &; mutable state uses mut. Non-Copy scalar source structs implement Owned. '
 'Bind groups retain buffer/texture/layout owners and pipelines retain shader/layout owners. '
 'Context-slot primitives snapshot retained native context references while selection/recovery control remains in V. '
 'Immediate closure bodies execute synchronously over borrowed local values. The asynchronous map callback is an owning native mapping ticket retaining its buffer, consumed/cancelled through final Drop; its adapter preserves sender failure logging and timeout/error distinctions.')

def write(suffix, data):
 (repo_path(ROOT, Path("docs") / (f'wgpu_renderer_{suffix}.json'))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')

def adapt(text, line):
 text=re.sub(r'^\s*//[!/]* ?', '',text)
 replacements={
  'WgpuSurfaceConfig':'SurfaceOptions','RendererState::Ready':'StateKind.ready','RendererState::Unconfigured':'StateKind.unconfigured','RendererState::Released':'StateKind.released',
  '`Some`':'a present option','`None`':'`none`','`Fifo`':'`.fifo`','`Mailbox`':'`.mailbox`',
  '[`replace_surface`](Self::replace_surface)':'`WgpuRenderer.replace_surface`',
  '[`wgpu::Instance`]':'`Resource` of kind `.instance`','[`WgpuContext`]':'`WgpuContext`',
  'Rc<RefCell<Option<WgpuContext>>>':'a shared `GpuContext` slot with retained context snapshots',
  'Arc<Device>/Arc<Queue>':'shared device and queue Resource owners','wgpu::':'native wgpu ',
  '`get_current_texture()`':'`NativeApi.acquire_frame`','`replace_surface`':'`WgpuRenderer.replace_surface`',
  '`destroy`':'`WgpuRenderer.destroy`','`scene.quads`':'`scene.quads` POD records',
 }
 for old,new in replacements.items():text=text.replace(old,new)
 return f'// Source L{line}: {text}'.rstrip()

def record(path):
 raw=path.read_bytes()
 blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
 assert blob==BLOB
 inv=inventory(path,True,True,True,True); inv['file']=SOURCE
 assert len(inv['functions'])==61 and len(inv['comments'])==141
 assert set(FUNCTIONS)=={f['source_line'] for f in inv['functions']}
 declared=declarations('wgpurenderer')
 def targets(symbols):
  expanded=[]
  for symbol in symbols:
   expanded.append(symbol)
   if '.' in symbol:
    receiver,method=symbol.split('.')
    helper=re.sub(r'(?<!^)(?=[A-Z])','_',receiver).lower()+'_'+method+'_impl'
    if helper in declared:expanded.append(helper)
  symbols=expanded
  assert all(s in declared for s in symbols), symbols
  assert all(not declared[s].endswith('_test.v') for s in symbols),symbols
  return {'v_symbols':symbols,'v_files':sorted({declared[s] for s in symbols})}
 def mapped_symbols(line):
  if line<50:return ['shader_source']
  if 111<=line<=124:return ['choose_surface_configuration']
  if 139<=line<=149:return ['WgpuRendererCore.write_instance_binding']
  if 155<=line<=162:return ['WgpuRendererCore.instance_allocation_layout']
  if 181<=line<=183:return ['new_renderer']
  if 184<=line<=195:return ['create_instance_texture']
  if 196<=line<=236:return ['new_renderer_core']
  if 237<=line<=273:return ['new_renderer_internal','WgpuRenderer.unconfigure_surface','WgpuRenderer.destroy']
  enclosing=next((f for f in inv['functions'] if f['source_line']<=line<=f['end_line']),None)
  owner=enclosing or next((f for f in inv['functions'] if f['source_line']>line),inv['functions'][-1])
  return FUNCTIONS[owner['source_line']]
 def mapped(line):return {'status':'translated',**targets(mapped_symbols(line))}
 funcs=[{**{k:f[k] for k in ('source_line','end_line','rust_owner','rust_name')},'status':'translated',**targets(FUNCTIONS[f['source_line']])} for f in inv['functions']]
 write('source_inventory',inv)
 ledger='wgpurenderer/source_comments.v'
 lines=['// SPDX-License-Identifier: Apache-2.0','// Original production comments, retained verbatim for audit.','module wgpurenderer','']
 comments=[]; blocks={}
 for i,c in enumerate(inv['comments'],1):
  marker=f"wgpu_renderer.rs:L{c['line']}:C{i:03d}"
  lines+=['// '+marker]+['// '+t for t in c['text'].splitlines()]+['']
  symbols=mapped_symbols(c['line']); symbol=symbols[0]
  adapted=adapt(c['text'],c['line'])
  blocks.setdefault(symbol,[]).append(adapted)
  comments.append({'source_line':c['line'],'text':c['text'],'marker':marker,'v_file':ledger,
   'translated_comment':adapted,'translated_v_file':declared[symbol],'implementation_symbols':symbols})
 (repo_path(ROOT, ledger)).write_text('\n'.join(lines).rstrip()+'\n')
 for name in sorted({declared[s] for s in blocks}):
  content=(repo_path(ROOT, name)).read_text()
  content=re.sub(r'// BEGIN WGPU SOURCE COMMENTS [^\n]*\n.*?// END WGPU SOURCE COMMENTS\n','',content,flags=re.S)
  for symbol,block in blocks.items():
   if declared[symbol]!=name:continue
   if '.' in symbol:
    receiver,method=symbol.split('.')
    pattern=rf'(?m)^(?:pub )?fn \([^\n]*\b{re.escape(receiver)}\) {re.escape(method)}\('
   else:pattern=rf'(?m)^(?:pub )?fn {re.escape(symbol)}\('
   match=re.search(pattern,content);assert match,(symbol,name)
   text='// BEGIN WGPU SOURCE COMMENTS '+symbol+'\n'+'\n'.join(block)+'\n// END WGPU SOURCE COMMENTS\n'
   content=content[:match.start()]+text+content[match.start():]
  (repo_path(ROOT, name)).write_text(content)
 write('comment_preservation',{'source':SOURCE,'comments':comments})
 production=''.join(raw.decode().splitlines(keepends=True)[:2573]); masked,_=mask_rust(production)
 line_at=lambda offset:masked[:offset].count('\n')+1
 macros=[{'source_line':line_at(m.start()),'rust_name':m[1]+'!',**mapped(line_at(m.start()))} for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked)]
 closures=[{'source_line':line,'source_parameters':production[a:b],'ownership':OWNERSHIP,**mapped(line)} for line,a,b in closure_sites(masked)]
 derives=[{'source_line':line_at(m.start()),'status':'translated','adaptation':'GlobalParams, PodBounds, SurfaceParams and GammaParams retain scalar-only copy semantics. Explicit byte encoders produce their GPU ABI layout; aggregate zero initialization corresponds to Zeroable.', 'v_files':['wgpurenderer/types.v','wgpurenderer/core.v']} for m in re.finditer(r'#\[derive\([^]]*\)\]',masked)]
 asyncs=[{'source_line':line_at(m.start()),'ownership':OWNERSHIP,**mapped(line_at(m.start()))} for m in re.finditer(r'\basync\s+(?:move\s+)?\{',masked)]
 write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'wgpurenderer','functions':funcs,'macros':macros,'closures':closures,'async_blocks':asyncs,'derives':derives,'ownership_adaptations':{'mode':'Unmodified V -ownership; no suppression or compiler patches.','captures':OWNERSHIP},'external_boundaries':'Native wgpu/device/platform resources; sibling WgpuContext, WgpuAtlas, PaintedPath.append_to, scene POD encoding, quad depth and gamma helpers. Local renderer decisions, descriptors, transport, recovery and readback execute in V. Bench-support headless API retained.'})
 assets=[]
 for asset in sorted((ROOT/'modules/platform/graphics/wgpurenderer/shaders').glob('*.wgsl')):
  data=asset.read_bytes();assets.append({'path':'crates/gpui_wgpu/src/'+asset.name,'v_file':str(asset.relative_to(ROOT)),'bytes':len(data),'sha256':hashlib.sha256(data).hexdigest(),'git_blob':hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()})
 write('upstream',{'rank':97,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':blob,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'lines':raw.count(b'\n'),'production_sections':inv['production_sections'],'production_functions':61,'interface_declarations':0,'production_comments':141,'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':len(asyncs),'excluded_test_helpers':0,'excluded_inline_test_modules':inv['excluded_inline_test_modules'],'license':'Apache-2.0','license_source':'crates/gpui_wgpu/Cargo.toml','shader_assets':assets})
 assert check('wgpurenderer','wgpu_renderer_translation_map.json','wgpu_renderer_source_inventory.json',61)
 print(f'WGPU: 61 functions, 141 comments, {len(macros)} macros, {len(closures)} closures, {len(derives)} derives')
if __name__=='__main__':
 path=Path(sys.argv[1]);record(path/SOURCE if path.is_dir() else path)
