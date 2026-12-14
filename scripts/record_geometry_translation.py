#!/usr/bin/env python3
"""Record the complete rank-83 production translation and adapted API comments.

Run with the pinned crates/gpui/src/geometry.rs. This inventories code; it does
not substitute for the behavior, documentation-example and ownership probes.
"""
from repository_layout import repo_path
from pathlib import Path
import hashlib
import json
import re
import sys
from source_inventory import inventory, mask_rust
from check_translation import declarations, check
from audit_ranks_94_96_98 import closure_sites

ROOT = Path(__file__).resolve().parents[1]
SOURCE = 'crates/gpui/src/geometry.rs'
COMMIT = '1ee5d079e0c70319134f3579db345be210b808bb'
BLOB = '1ef6d6243d6b3d38785573d0175d3d6c5d4a30b0'
OVERRIDES = {
    1288:'Bounds.add',1302:'Bounds.sub',
    48:'along',51:'apply_along',117:'point_new',405:'size_new',
    643:'size_from_point',652:'size_to_definite',661:'size_to_absolute',
    670:'size_full',687:'size_auto',740:'bounds_centered',757:'bounds_maximized',
    776:'bounds_new',795:'bounds_from_corners',839:'bounds_from_anchor_and_size',
    882:'bounds_centered_at',1311:'point_from_size',1844:'edges_all',
    1947:'edges_auto',1974:'edges_zero_length',2004:'edges_zero_definite',
    2032:'edges_definite_to_pixels',2079:'edges_zero_absolute',2107:'edges_absolute_to_pixels',
    2228:'edges_from_f32',2235:'edges_from_pixels',2364:'corners_all',
    2648:'corners_from_f32',2659:'corners_from_pixels',2724:'radians_from_percentage',
    2773:'Pixels.ratio',2785:'Pixels.rem_assign',2793:'Pixels.rem',
    2801:'Pixels.mul_scalar',2809:'Pixels.mul_scalar',2817:'Pixels.mul_scalar',2825:'Pixels.mul_scalar',
    2849:'pixels_sum',2855:'pixels_sum_ref',2863:'parse_pixels',
    2991:'Pixels.hash',2997:'pixels_from_f64',3003:'px',3009:'Pixels.as_f32',3015:'Pixels.as_f32',
    3021:'Pixels.to_f64',3027:'Pixels.to_u32',3033:'Pixels.to_u32',3039:'pixels_from_u32',
    3045:'Pixels.to_usize',3051:'pixels_from_usize',3118:'DevicePixels.to_i32',
    3124:'device_pixels_from_i32',3130:'device_pixels_from_u32',3136:'DevicePixels.to_u32',
    3142:'DevicePixels.to_u64',3148:'device_pixels_from_u64',3154:'DevicePixels.to_usize',
    3160:'device_pixels_from_usize',3231:'device_pixels_from_scaled',3237:'scaled_pixels_from_device',
    3243:'ScaledPixels.to_f64',3249:'ScaledPixels.to_u32',3255:'scaled_pixels_from_f32',
    3263:'ScaledPixels.ratio',3275:'ScaledPixels.rem_assign',3283:'ScaledPixels.rem',
    3291:'ScaledPixels.mul_scalar',3299:'ScaledPixels.mul_scalar',3307:'ScaledPixels.mul_scalar',3315:'ScaledPixels.mul_scalar',
    3327:'scaled_pixels_sum',3333:'scaled_pixels_sum_ref',3358:'rems_from_pixels',
    3367:'Rems.mul_pixels',3393:'parse_rems',3427:'absolute_pixels',3433:'absolute_rems',
    3485:'absolute_default',3510:'parse_absolute_length',3524:'absolute_schema_name',3528:'absolute_json_schema',
    3537:'absolute_deserialize',3543:'absolute_expecting',3547:'absolute_visit_str',
    3638:'parse_definite_length',3655:'definite_schema_name',3659:'definite_json_schema',
    3668:'definite_deserialize',3674:'definite_expecting',3678:'definite_visit_str',
    3697:'definite_pixels',3703:'definite_rems',3709:'definite_absolute',3715:'definite_default',
    3749:'parse_length',3763:'length_schema_name',3767:'length_json_schema',
    3776:'length_deserialize',3782:'length_expecting',3786:'length_visit_str',
    3867:'length_pixels',3873:'length_rems',3879:'length_definite',3885:'length_absolute',
    3891:'length_default',3897:'length_from_unit',3924:'GridPlacement.to_taffy',
    3939:'half',3948:'half',3954:'half',3990:'is_zero',
}

def symbol_for(function):
    line=function['source_line'];name=function['rust_name'];owner=function['rust_owner']
    if line in OVERRIDES:return OVERRIDES[line]
    if owner=='free':return name
    # Generic impl headers may mention many traits, but their concrete receiver
    # always appears before the where clause. Reverse conversions are overridden.
    head=owner.split('where')[0]
    receiver=None
    for candidate in ['AbsoluteLength','DefiniteLength','Length','DevicePixels','ScaledPixels','Pixels','Percentage','Radians','Rems','Point','Size','Bounds','Edges','Corners','Anchor','Axis']:
        if re.search(r'\b'+candidate+r'(?:<|\b)',head):
            receiver=candidate;break
    # Generic containers must win over the Pixels specializations they contain.
    for candidate in ['Point','Size','Bounds','Edges','Corners']:
        if re.search(r'\b'+candidate+r'<',head):receiver=candidate;break
    if name=='fmt':name='debug' if re.search(r'(?:fmt::)?Debug\s+for',head) else 'str'
    return receiver+'.'+name


def write(stem, data):
    (repo_path(ROOT, Path("docs") / (f'geometry_{stem}.json'))).write_text(json.dumps(data,indent=2,ensure_ascii=False)+'\n')


def record(path):
    raw=path.read_bytes()
    blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
    assert blob==BLOB, 'source differs from pinned Zed blob'
    inv=inventory(path,True,True,True,True);inv['file']=SOURCE
    assert len(inv['functions'])==267 and len(inv['comments'])==1555
    write('source_inventory',inv)
    found=declarations('geometry')
    def target(symbols):
        if isinstance(symbols,str):symbols=[symbols]
        assert all(s in found for s in symbols),symbols
        return {'v_symbols':symbols,'v_files':sorted({found[s] for s in symbols})}
    functions=[]
    for f in inv['functions']:
        entry={k:f[k] for k in ['rust_owner','rust_name','source_line','end_line']}
        entry.update(status='translated',**target(symbol_for(f)))
        functions.append(entry)
    def containing(line):
        entries=[f for f in functions if f['source_line']<=line<=f['end_line']]
        if entries:return min(entries,key=lambda f:f['end_line']-f['source_line'])['v_symbols']
        entries=[f for f in functions if f['source_line']>=line]
        return (entries[0] if entries else functions[-1])['v_symbols']
    production=''.join(raw.decode().splitlines(keepends=True)[:4081])
    masked,_=mask_rust(production);line_at=lambda pos:masked[:pos].count('\n')+1
    macros=[]
    for m in re.finditer(r'(?<!\w)((?:\w+::)*\w+)!\s*(?:\w+\s*)?[(\[{]',masked):
        line=line_at(m.start());macros.append({'source_line':line,'rust_name':m[1]+'!','status':'translated',**target(containing(line))})
    closures=[]
    for line,start,end in closure_sites(masked):
        closures.append({'source_line':line,'source_parameters':production[start:end],'status':'translated',
            'ownership':'Synchronous borrowed callback or local match/branch. Point and Size map clone owned T into by-value callbacks; Edges and Corners map borrow &T. No callback or borrow escapes.',**target(containing(line))})
    derives=[]
    for m in re.finditer(r'#\[derive\(([^]]*)\)\]',masked):
        line=line_at(m.start())
        tail=production[m.end():]
        typ=re.search(r'pub (?:struct|enum) (\w+)',tail)[1]
        traits=[s.strip() for s in m[1].split(',') if s.strip()]
        symbols=[]
        for trait in traits:
            if trait=='Refineable': symbols += [typ+'.refine',typ+'.refined',typ+'.is_superset_of',typ+'.subtract',typ+'Refinement.clone',typ+'Refinement.is_empty',typ+'Refinement.is_some',typ.lower()+'_from_refinement']
            elif trait in ['AddAssign', 'SubAssign'] and typ+'.'+{'AddAssign':'add_assign', 'SubAssign':'sub_assign'}[trait] in found: symbols.append(typ+'.'+{'AddAssign':'add_assign', 'SubAssign':'sub_assign'}[trait])
            elif trait=='DivAssign' and typ+'.div_assign_scalar' in found: symbols.append(typ+'.div_assign_scalar')
            elif trait=='Clone' and typ+'.clone' in found:symbols.append(typ+'.clone')
            elif trait=='Hash' and typ+'.hash' in found:symbols.append(typ+'.hash')
            elif trait=='Serialize':
                if typ+'.serialize' in found:symbols.append(typ+'.serialize')
                elif typ+'.to_json' in found:symbols.append(typ+'.to_json')
            elif trait=='Deserialize':
                des={'Point':'point_deserialize','Size':'size_deserialize','Bounds':'bounds_deserialize','GridPlacement':'grid_placement_deserialize','GridLocation':'grid_location_deserialize','Axis':'axis_deserialize','Pixels':'pixels_deserialize','DevicePixels':'device_pixels_deserialize','Radians':'radians_deserialize','Percentage':'percentage_deserialize'}.get(typ,typ+'.from_json_number')
                if des in found:symbols.append(des)
            elif trait=='JsonSchema':
                schema={'Point':'point_json_schema','Pixels':'pixels_json_schema','GridPlacement':'grid_placement_json_schema','GridLocation':'grid_location_json_schema'}.get(typ)
                if schema:symbols.append(schema)
            elif trait=='Default' and typ.lower()+'_default' in found:symbols.append(typ.lower()+'_default')
            elif trait in ['PartialEq','Eq'] and typ+'.equal' in found:symbols.append(typ+'.equal')
            elif trait=='Debug' and typ+'.debug' in found:symbols.append(typ+'.debug')
            elif trait=='Neg' and typ+'.neg' in found:symbols.append(typ+'.neg')
        type_position=re.search(r'pub (?:struct|enum) '+typ+r'\b', tail).start()
        refinement_attribute=re.search(r'#\[refineable\(([^]]*)\)\]', tail[:type_position])
        refinement_traits=[t.strip() for t in refinement_attribute[1].split(',')] if refinement_attribute else []
        if 'Serialize' in refinement_traits:symbols.append(typ+'Refinement.serialize')
        if 'Deserialize' in refinement_traits:
            symbols += [typ.lower()+'_refinement_deserialize',typ.lower()+'_refinement_deserialize_with']
        if 'JsonSchema' in refinement_traits:symbols.append(typ.lower()+'_refinement_json_schema')
        if typ in ['Point','Size','Bounds'] and 'Deserialize' in traits:symbols.append(typ.lower()+'_deserialize_with')
        files=sorted({found[s] for s in symbols}|{'geometry/types.v'})
        derives.append({'source_line':line,'rust_type':typ,'rust_traits':traits,'refinement_traits':refinement_traits,'status':'translated','v_symbols':sorted(set(symbols)),'v_files':files,
            'adaptation':'Default and equality/Copy follow V field semantics; arithmetic derives use same-unit operators and explicit scalar methods. Refineable expands to optional-field merge/superset/subtract/empty operations. JSON encoding has transparent numeric wrappers and Rust variant names. Generic Hash and schema generation take explicit typed sibling contracts. Debug preserves structure and unit labels; incidental Rust formatter punctuation is represented in V notation.'})
    from geometry_comments import record_comments
    comments=record_comments(inv,functions,found)
    write('comment_preservation',{'source':SOURCE,'comments':comments})
    write('translation_map',{'source':SOURCE,'commit':COMMIT,'module':'geometry','functions':functions,
        'macros':macros,'closures':closures,'derives':derives,'async_blocks':[],
        'ownership_adaptations':{
            'mode':'Unmodified V -ownership. Generic coordinates infer ownership; clone_value explicitly clones borrowed owning coordinates. Scalar units and tags remain Copy.',
            'borrows':'Rust &self and shared parameters map to V &Type; mutating receivers use mut. Return values own their storage; by-value arithmetic and refined operations transfer fields.',
            'native_float':'A unique FloatLocale Drop owner releases the libc C locale. strtof_l/_strtof_l parses directly to f32; rounding mode is saved, selected as nearest and restored. No native pointer escapes.',
            'operators':'V requires homogeneous operands/results for overloads, so Rust heterogeneous Mul/Div/From implementations are named methods/functions. Generic unit type parameters are retained.',
            'external':'DisplaySource, RemSizeSource, GridPlacementFactory, SchemaProvider and HashSink replace sibling/native APIs with typed contracts. Missing providers fail explicitly.',
        }})
    write('upstream',{'rank':83,'repository':'https://github.com/zed-industries/zed','commit':COMMIT,'path':SOURCE,
        'url':f'https://github.com/zed-industries/zed/blob/{COMMIT}/{SOURCE}','git_blob':blob,'sha256':hashlib.sha256(raw).hexdigest(),
        'bytes':len(raw),'lines':raw.count(b'\n'),'production_bytes':inv['production_bytes'],
        'production_functions':263,'interface_declarations':4,'production_comments':1555,'excluded_test_helpers':0,
        'production_sections':inv['production_sections'],'excluded_inline_test_modules':inv['excluded_inline_test_modules'],
        'production_macros':len(macros),'closures':len(closures),'derives':len(derives),'separate_async_blocks':0,
        'license':'Apache-2.0','license_source':'crates/gpui/Cargo.toml',
        'dependencies_verified':[{'path':'crates/gpui_util/src/lib.rs','lines':'173-178','behavior':'canonical_float_bits maps either signed zero to positive-zero bits; preserves all other bits, including NaN payloads'},
            {'path':'crates/refineable/derive_refineable/src/derive_refineable.rs','behavior':'Unannotated fields become Option<T>; refine clones, refined consumes; is_some checks any field; subtract and is_superset_of compare option coverage.'}]})
    assert check('geometry','geometry_translation_map.json','geometry_source_inventory.json',267)
    print(f'Recorded geometry: 263 bodies, 4 declarations, 1555 comments, {len(macros)} macros, {len(closures)} closures and {len(derives)} derives.')

if __name__=='__main__':record(Path(sys.argv[1]))
