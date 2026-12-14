#!/usr/bin/env python3
"""Emit declarative V builders for page_data.rs lines 85--3416.

Usage: python scripts/emit_settings_general.py SOURCE_PAGE_DATA_RS [REPO_ROOT]
This source-specific balanced extractor preserves literal metadata and typed
lenses. Nontrivial callback bodies remain handwritten in *_pages.v. Unexpected
source structures raise an error instead of being silently skipped.
"""
from pathlib import Path
import json, re, sys

REPO = Path(sys.argv[2]).resolve() if len(sys.argv)>2 else Path(__file__).resolve().parents[1]
ROOT = REPO.parent
SOURCE = Path(sys.argv[1]).resolve() if len(sys.argv)>1 else ROOT / 'zed-upstream/crates/settings_ui/src/page_data.rs'
sys.path.insert(0, str(REPO/'scripts'))
from source_inventory import mask_rust, inventory

source = SOURCE.read_text()
masked, comments = mask_rust(source)
pairs = {}
stack = []
for pos, char in enumerate(masked):
    if char in '{[(': stack.append((char,pos))
    elif char in '}])':
        opened, begin = stack.pop()
        assert (opened,char) in [('{','}'),('[',']'),('(',')')], (pos,opened,char)
        pairs[begin] = pos

def line(pos): return source.count('\n',0,pos)+1

def struct_fields(begin, end, names):
    starts = []
    pos = begin+1
    while pos < end:
        if masked[pos] in '{[(':
            pos = pairs[pos]+1
            continue
        match = re.match(r'\b(\w+)\s*:(?!:)',masked[pos:end])
        if match and match[1] in names:
            starts.append((match[1],pos,pos+match.end()))
            pos += match.end()
            continue
        pos += 1
    result = {}
    for idx,(name,key_start,value_start) in enumerate(starts):
        value_end = starts[idx+1][1] if idx+1 < len(starts) else end
        raw = source[value_start:value_end].strip()
        if raw.endswith(','): raw=raw[:-1].rstrip()
        result[name]=raw
    return result

def literal(text):
    assert text.startswith('"'), text
    return json.loads(text)

function_records=[]
for entry in inventory(SOURCE)['functions']:
    if 85 <= entry['source_line'] <= 3416:
        record={key:val for key,val in entry.items() if key not in ['body_comments','test_only']}
        parent = next((x for x in reversed(function_records) if x['source_line']<record['source_line']<=x['end_line'] and x['rust_name'].endswith('_page')),None)
        record['v_name'] = (parent['rust_name'].removesuffix('_page')+'_' if parent else '')+record['rust_name']
        function_records.append(record)

def owner(pos):
    ln=line(pos)
    return next(x for x in reversed(function_records) if x['source_line']<=ln<=x['end_line'])

setting_records=[]
for m in re.finditer(r'\bSettingItem\s*\{',masked):
    if not 85<=line(m.start())<=3416: continue
    begin=masked.index('{',m.start()); end=pairs[begin]
    outer=struct_fields(begin,end,{'title','description','files','field','metadata'})
    fmatch=re.search(r'\bSettingField\s*\{',masked[begin:end])
    assert fmatch, (line(begin),outer)
    fbegin=masked.index('{',begin+fmatch.start()); fend=pairs[fbegin]
    fields=struct_fields(fbegin,fend,{'organization_override','json_path','pick','write'})
    assert fields['organization_override']=='None'
    jpath=re.fullmatch(r'Some\(("(?:[^"\\]|\\.)*")\)',fields['json_path'])
    assert jpath, fields
    record={'source_line':line(m.start()),'end_line':line(end),'section':owner(m.start())['v_name'],
        'title':literal(outer['title']),'description':literal(outer['description']),
        'files':outer['files'],'json_path':literal(jpath[1]),'pick':fields['pick'],'write':fields['write'],
        'metadata':outer['metadata'],'unimplemented':'.unimplemented()' in outer['field']}
    record['v_name']=record['section']+'_field_'+str(record['source_line'])
    setting_records.append(record)

def vstr(value):
    return "'"+value.replace('\\','\\\\').replace("'","\\'").replace('$','\\$').replace('\n','\\n').replace('\r','\\r').replace('\t','\\t')+"'"

CUSTOM={
    398:('general_entire_settings_pick','general_scoped_settings_write'),
    413:('general_entire_settings_pick','general_scoped_settings_write'),
    523:(None,'general_suggest_extensions_write'),
    561:('appearance_theme_mode_pick','appearance_theme_mode_write'),
    625:('appearance_theme_name_pick','appearance_theme_name_write'),
    654:('appearance_theme_appearance_pick','appearance_theme_appearance_write'),
    681:('appearance_theme_light_pick','appearance_theme_light_write'),
    708:('appearance_theme_dark_pick','appearance_theme_dark_write'),
    740:('appearance_icon_theme_mode_pick','appearance_icon_theme_mode_write'),
    806:('appearance_icon_theme_name_pick','appearance_icon_theme_name_write'),
    835:('appearance_icon_theme_appearance_pick','appearance_icon_theme_appearance_write'),
    862:('appearance_icon_theme_light_pick','appearance_icon_theme_light_write'),
    889:('appearance_icon_theme_dark_pick','appearance_icon_theme_dark_write'),
    969:('appearance_buffer_line_height_mode_pick','appearance_buffer_line_height_mode_write'),
    1029:('appearance_buffer_custom_line_height_pick','appearance_buffer_custom_line_height_write'),
    1273:('appearance_markdown_font_family_pick',None),
    1297:('appearance_markdown_code_font_family_pick',None),
    1743:(None,'write_vim_mode'),
    1755:(None,'write_helix_mode'),
    1787:('editor_auto_save_mode_pick','editor_auto_save_mode_write'),
    1844:('editor_auto_save_delay_pick','editor_auto_save_delay_write'),
    2499:('editor_git_gutter_width_mode_pick','editor_git_gutter_width_mode_write'),
    2553:('editor_git_gutter_custom_width_pick','editor_git_gutter_custom_width_write'),
}

dynamic_definitions={
    560:('appearance_theme_dynamic',561,'appearance_theme_discriminant',[[625],[654,681,708]]),
    739:('appearance_icon_theme_dynamic',740,'appearance_icon_theme_discriminant',[[806],[835,862,889]]),
    968:('appearance_buffer_line_height_dynamic',969,'appearance_buffer_line_height_discriminant',[[],[],[1029]]),
    1786:('editor_auto_save_dynamic',1787,'editor_auto_save_discriminant',[[],[1844],[],[]]),
    2498:('editor_git_gutter_width_dynamic',2499,'editor_git_gutter_width_discriminant',[[],[2553]]),
}

def field_factory(item):
    write=''.join(item['write'].split())
    match=re.search(r'settings_content((?:\.[a-z_0-9]+(?:\(\))?)+)=value;',write)
    path=match[1][1:].replace('.get_or_insert_default()','') if match else ''
    pick_cb,write_cb=CUSTOM.get(item['source_line'],(None,None))
    if item['source_line']==523:path='extension.suggest_extensions'
    if item['source_line'] in [1743,1755]:path=item['json_path']
    assert path or pick_cb, item
    item['path']=path
    item['pick_callback']=pick_cb
    item['write_callback']=write_cb
    fallback=[]
    for m in re.finditer(r'\.or\(settings_content((?:\s*\.\s*[a-z_0-9]+)+)\s*\.\s*as_ref\(\)\)',item['pick']):
        fallback.append(re.sub(r'\s+','',m[1])[1:])
    item['fallback_paths']=fallback
    fields=[f'\t\tsource_line: {item["source_line"]}',f'\t\tjson_path: {vstr(item["json_path"])}']
    if path:fields.append(f'\t\tpath: {vstr(path)}')
    if fallback and not pick_cb: fields.append('\t\tfallback_paths: ['+', '.join(vstr(x) for x in fallback)+']')
    if pick_cb:fields.append('\t\tpick_fn: '+pick_cb)
    if write_cb:fields.append('\t\twrite_fn: '+write_cb)
    if item['source_line']==523:fields.append('\t\tdefault_value: sv_bool(true)')
    if item['unimplemented']:fields.append('\t\tunimplemented: true')
    result=[f'// page_data.rs:{item["source_line"]} — {item["json_path"]}',f'fn {item["v_name"]}() SettingItem {{','\treturn SettingItem{',
        f'\t\tsource_line: {item["source_line"]}',f'\t\ttitle: {vstr(item["title"])}',f'\t\tdescription: {vstr(item["description"])}',
        '\t\tfield: SettingField{']
    result.extend('\t'+x for x in fields)
    result.append('\t\t}')
    if item['metadata']!='None':
        assert re.sub(r'\s','',item['metadata'])=='Some(Box::new(SettingsFieldMetadata{should_do_titlecase:Some(false),..Default::default()}))', item['metadata']
        result.append('\t\tmetadata: SettingsFieldMetadata{should_do_titlecase: false}')
    result.extend([f'\t\tfiles: {item["files"].lower()}','\t}','}',''])
    return '\n'.join(result)

def category(name):
    if name.startswith('appearance_'):return 'appearance'
    if name.startswith('editor_'):return 'editor'
    return 'general'

def generate():
    outdir=REPO/'modules/settings/settingspage';outdir.mkdir(exist_ok=True)
    records_by_line={x['source_line']:x for x in setting_records}
    data={x:['// SPDX-License-Identifier: GPL-3.0-or-later','module settingspage','', '// Metadata and lens wiring translated from the pinned page_data.rs source.',''] for x in ['general','appearance','editor']}
    for item in setting_records:
        data[category(item['v_name'])].append(field_factory(item))
    for number,(name,discriminant,picker,groups) in dynamic_definitions.items():
        chunks=[f'// page_data.rs:{number}',f'fn {name}() DynamicItem {{','\treturn DynamicItem{',f'\t\tsource_line: {number}',
            f'\t\tdiscriminant: {records_by_line[discriminant]["v_name"]}()',f'\t\tpick_discriminant: {picker}', '\t\tfields: [']
        for group in groups:
            chunks.append('\t\t\t'+('['+', '.join(records_by_line[n]['v_name']+'()' for n in group)+']' if group else '[]SettingItem{}')+',')
        chunks.extend(['\t\t]','\t}','}',''])
        data[category(name)].append('\n'.join(chunks))
    section_items={}
    for m in re.finditer(r'\bSettingsPageItem::(SectionHeader|SettingItem|DynamicItem|ActionLink|SubPageLink)\s*\(',masked):
        if not 85<=line(m.start())<=3416:continue
        own=owner(m.start())
        if own['rust_name'].endswith('_page'):continue
        begin=masked.index('(',m.start());end=pairs[begin]
        typ=m[1]
        if typ=='SectionHeader':
            expr='section('+vstr(literal(source[begin+1:end].strip()))+')'
        elif typ=='SettingItem':
            target=next(s for s in setting_records if s['source_line']==line(m.start()))
            expr='setting('+target['v_name']+'())'
        elif typ=='DynamicItem':
            expr='dynamic('+dynamic_definitions[line(m.start())][0]+'())'
        elif typ=='ActionLink':
            assert line(m.start())==1695
            expr='action(ActionLink{source_line: 1695, title: \'Edit Keybindings\', description: \'Customize keybindings in the keymap editor.\', button_text: \'Open Keymap\', files: user, handler: general_open_keymap})'
        else:raise ValueError((line(m.start()),typ))
        section_items.setdefault(own['v_name'],[]).append(expr)
    for fn in function_records:
        if fn['rust_name'].endswith('_page'):continue
        name=fn['v_name'];assert name in section_items,name
        chunks=[f'// page_data.rs:{fn["source_line"]}',f'fn {name}(_ &PageContext) []SettingsPageItem {{','\treturn [']
        chunks.extend('\t\t'+x+',' for x in section_items[name])
        chunks.extend(['\t]','}',''])
        data[category(name)].append('\n'.join(chunks))
    for key,lines in data.items():
        (outdir/(key+'_data.v')).write_text('\n'.join(lines)+'\n')
    ledger=['module settingspage','', '// Original production comments; line numbers refer to the pinned Rust source.','']
    for c in comments:
        if 85<=line(c['start'])<=3416:
            ledger.append('// page_data.rs:'+str(line(c['start'])))
            ledger.extend('// '+ln for ln in c['text'].splitlines())
            ledger.append('')
    (outdir/'general_comments.v').write_text('\n'.join(ledger)+'\n')
    mapping={'source':'crates/settings_ui/src/page_data.rs','range':[85,3416],'functions':[],'settings':[],'dynamic_items':[],'actions':[],'subpages':[],'closures':[]}
    for f in function_records:
        mapping['functions'].append({k:v for k,v in f.items() if k!='v_name'}|{'status':'translated','v_symbols':[f['v_name']]})
    for item in setting_records:
        entry={k:v for k,v in item.items() if k not in ['pick','write','metadata','v_name']}
        entry['v_symbols']=[item['v_name']]+[x for x in [item['pick_callback'],item['write_callback']] if x]
        entry['callbacks']=[{'rust_kind':'pick','status':'translated','v_symbol':item['pick_callback'] or 'SettingField.pick','path':item['path']},
            {'rust_kind':'write','status':'translated','v_symbol':item['write_callback'] or 'SettingField.write','path':item['path']}]
        entry['metadata']=item['metadata']
        mapping['settings'].append(entry)
    for ln,(name,discriminant,picker,groups) in dynamic_definitions.items():
        mapping['dynamic_items'].append({'source_line':ln,'v_symbols':[name,picker],'discriminant':discriminant,'fields':groups,'status':'translated'})
    mapping['actions'].append({'source_line':1695,'v_symbols':['general_open_keymap'],'status':'translated'})
    mapping['subpages'].append({'source_line':93,'v_symbols':['developer_page'],'condition':'PageContext.feature_flag_overrides_enabled','renderer':'crate::pages::render_feature_flags_page','status':'translated'})
    for m in re.finditer(r'\|[^|\n]*\|',masked):
        ln=line(m.start())
        if not 85<=ln<=3416:continue
        params=source[m.start():m.end()]
        own=owner(m.start())
        contained=next((x for x in setting_records if x['source_line']<=ln<=x['end_line']),None)
        if contained:
            source_start=source.find(contained['pick'],sum(len(x)+1 for x in source.splitlines()[:contained['source_line']-1]))
            in_pick=source_start<=m.start()<source_start+len(contained['pick'])
            kind='pick' if in_pick else 'write'
            symbol=contained[kind+'_callback'] or ('SettingField.'+kind)
        elif 1695<=ln<=1710:
            kind='action';symbol='general_open_keymap'
        else:
            dynamic_start=next((x for x in reversed(list(dynamic_definitions)) if x<=ln),None)
            assert dynamic_start is not None,(ln,params)
            name,discriminant,picker,groups=dynamic_definitions[dynamic_start]
            kind='pick_discriminant' if 'settings_content' in params else 'variant_fields'
            symbol=picker if kind=='pick_discriminant' else name
        mapping['closures'].append({'source_line':ln,'parameters':params,'kind':kind,'v_symbols':[symbol],'status':'translated'})
    (REPO/'translations/mappings/shared/page_data_general_map.json').write_text(json.dumps(mapping,indent=2,ensure_ascii=False)+'\n')

if __name__=='__main__':
    generate()
    (REPO/'translations/reports/page_data_general_fields.json').write_text(json.dumps({'functions':function_records,'settings':setting_records},indent=2,ensure_ascii=False)+'\n')
    print('Generated:',len(function_records),'functions,',len(setting_records),'settings,',len(dynamic_definitions),'dynamic items')
