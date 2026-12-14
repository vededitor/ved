#!/usr/bin/env python3
"""Translate rank-83 API prose and Rust examples to checked V examples."""
from repository_layout import repo_path
from pathlib import Path
import re

ROOT=Path(__file__).resolve().parents[1]

def split_top(text):
    parts=[];start=0;depth=0;quote=None;escape=False
    for i,ch in enumerate(text):
        if quote:
            if escape:escape=False
            elif ch=='\\':escape=True
            elif ch==quote:quote=None
        elif ch in '\"\'':quote=ch
        elif ch in '({[':depth+=1
        elif ch in ')}]':depth-=1
        elif ch==',' and depth==0:parts.append(text[start:i].strip());start=i+1
    last=text[start:].strip()
    if last:parts.append(last)
    return parts

def matching(text,start):
    stack=[];quote=None;escape=False
    for i in range(start,len(text)):
        ch=text[i]
        if quote:
            if escape:escape=False
            elif ch=='\\':escape=True
            elif ch==quote:quote=None
        elif ch in '\"\'':quote=ch
        elif ch in '({[':stack.append(ch)
        elif ch in ')}]':
            stack.pop()
            if not stack:return i
    raise ValueError(text[start:])

REPLACE={
    'Point::new':'point_new','Bounds::new':'bounds_new','Bounds::from_corners':'bounds_from_corners',
    'Edges::all':'edges_all','Corners::all':'corners_all','Edges::auto':'edges_auto',
    'Edges::<Length>::zero':'edges_zero_length','Edges::<DefiniteLength>::zero':'edges_zero_definite',
    'Edges::<AbsoluteLength>::zero':'edges_zero_absolute','Pixels::ZERO':'pixels_zero',
    'ScaledPixels::from':'scaled_pixels_from_f32','Pixels::from':'px','Rems':'Rems',
    'Length::Definite':'length_definite','Length::Auto':'auto()',
    'DefiniteLength::from':'definite_pixels','DefiniteLength::Absolute':'definite_absolute',
    'DefiniteLength::Fraction':'relative','AbsoluteLength::Pixels':'absolute_pixels',
    'AbsoluteLength::Rems':'absolute_rems',
}
for n in ['TopLeft','TopRight','BottomLeft','BottomRight','TopCenter','BottomCenter','LeftCenter','RightCenter']:
    snake=re.sub(r'(?<!^)(?=[A-Z])','_',n).lower();REPLACE['Anchor::'+n]='Anchor.'+snake
REPLACE.update({'Axis::Horizontal':'Axis.horizontal','Axis::Vertical':'Axis.vertical'})

def translate_example(code):
    code=re.sub(r'^\s*#?\s*use gpui::.*?;\s*$', '',code,flags=re.M)
    for a,b in sorted(REPLACE.items(),key=lambda x:-len(x[0])):code=code.replace(a,b)
    code=re.sub(r'\bRems\(', 'rems(',code)
    code=re.sub(r'\bDevicePixels\(([^()]+)\)', r'DevicePixels{\1}',code)
    code=code.replace('p.map(|coord| coord as f32)', 'p.map[f32](fn (coord int) f32 { return f32(coord) })')
    code=code.replace('my_size.map(|dimension| dimension as f32 * 1.5)', 'my_size.map[f32](fn (dimension int) f32 { return f32(dimension) * f32(1.5) })')
    code=code.replace('bounds.map(|value| value as f64 * 1.5)', 'bounds.map[f64](fn (value f64) f64 { return value * 1.5 })')
    code=code.replace('bounds.map_origin(|value| value * 1.5)', 'bounds.map_origin(fn (value f64) f64 { return value * 1.5 })')
    code=code.replace('bounds.map_size(|value| value * 1.5)', 'bounds.map_size(fn (value f64) f64 { return value * 1.5 })')
    code=code.replace('edges.map(|&value| value as f32 * 1.1)', 'edges.map[f32](fn (value &int) f32 { return f32(*value) * f32(1.1) })')
    code=re.sub(r'edges.any\(\|value\| \*value ([=>]+) (\d+)\)',r'edges.any(fn (value &int) bool { return *value \1 \2 })',code)
    code=code.replace('corners.map(|&px| rems(f32::from(px) / 16.0))', 'corners.map[Rems](fn (value &Pixels) Rems { return rems(value.value / f32(16)) })')
    # Rewrite innermost generic struct literals to explicit generic constructors.
    rx=re.compile(r'\b(Point|Size|Bounds|Edges|Corners)\s*\{')
    while True:
        matches=list(rx.finditer(code))
        if not matches:break
        m=matches[-1];end=matching(code,m.end()-1)
        fields={}
        for part in split_top(code[m.end():end]):
            key,value=part.split(':',1);fields[key.strip()]=value.strip()
        name=m[1];joined=' '.join(fields.values())
        if any(x in joined for x in ['definite_absolute(', 'definite_pixels(', 'relative(']):typ='DefiniteLength'
        elif any(x in joined for x in ['absolute_pixels(', 'absolute_rems(']):typ='AbsoluteLength'
        elif 'scaled_pixels_from_f32(' in joined:typ='ScaledPixels'
        elif 'px(' in joined:typ='Pixels'
        elif 'rems(' in joined:typ='Rems'
        elif re.search(r'\d\.\d',joined):typ='f32' if '.map[f32]' in code else 'f64'
        else:typ='int'
        if name=='Point':replacement=f"point[{typ}]({fields['x']}, {fields['y']})"
        elif name=='Size':replacement=f"size[{typ}]({fields['width']}, {fields['height']})"
        elif name=='Bounds':replacement=f"bounds({fields['origin']}, {fields['size']})"
        else:replacement=name+'['+typ+']{'+', '.join(k+': '+v for k,v in fields.items())+'}'
        code=code[:m.start()]+replacement+code[end+1:]
    # V's borrowed callback API is explicit; heterogeneous conversions are named.
    code=code.replace('edges.to_pixels(parent_size, rem_size)', 'edges_definite_to_pixels(edges, parent_size, rem_size)')
    code=code.replace('edges.to_pixels(rem_size)', 'edges_absolute_to_pixels(edges, rem_size)')
    code=code.replace('println!("{:?}", point)', 'println(point)')
    for macro in ['assert_eq!','assert!']:
        while macro+'(' in code:
            start=code.index(macro+'(');op=start+len(macro);end=matching(code,op)
            args=split_top(code[op+1:end]);statement='assert '+(args[0]+' == '+args[1] if macro=='assert_eq!' else args[0])
            code=code[:start]+statement+code[end+1:]
    code=re.sub(r'\blet mut (\w+)\s*=',r'mut \1 :=',code)
    code=re.sub(r'\blet (\w+)\s*=',r'\1 :=',code)
    # The only mutable upstream example never actually mutates its variable.
    code=code.replace('mut bounds :=','bounds :=')
    code=re.sub(r'(?<=\d)\.(?=[,)])','.0',code)
    # V diagnoses a call as ambiguous when a local has the constructor's name.
    for name in ['bounds', 'point', 'size']:
        if re.search(r'\b'+name+r'\s*:=', code):
            code=re.sub(r'(?<!\.)\b'+name+r'\b(?!\s*(?:\[|\())', name+'_value', code)
    code=code.replace('display_scale_factor := 2.0', 'display_scale_factor := f32(2.0)')
    code=code.replace('bytes_per_pixel := 4', 'bytes_per_pixel := u8(4)')
    code=code.replace(';','')
    lines=[line.rstrip() for line in code.strip().splitlines()]
    code='\n'.join(lines)
    # Float generic constructors must agree with the fn's result, while the
    # source integer inputs to the callback stay integer.
    if 'p.map[f32]' in code:
        code=code.replace('point[int](3.0, 4.0)','point[f32](3.0, 4.0)')
    if 'edges.map[f32]' in code:
        code=code.replace('Edges[f64]{','Edges[f32]{')
    code=code.replace('println(point_value) // Outputs: point[int](10, 20)', 'println(point_value.debug()) // Outputs: Point { x: 10, y: 20 }')
    return code

def adapt_group(comments):
    raw='\n'.join(re.sub(r'^//[/!]?[ ]?', '',c['text']) for c in comments)
    examples=[]
    def fenced(m):
        v=translate_example(m[1]);examples.append(v);return '```v\n'+v+'\n```'
    adapted=re.sub(r'```[^\n]*\n(.*?)```',fenced,raw,flags=re.S)
    for a,b in sorted(REPLACE.items(),key=lambda x:-len(x[0])):adapted=adapted.replace(a,b)
    adapted=re.sub(r'\b(Point|Size|Bounds|Edges|Corners)<([^>]+)>',r'\1[\2]',adapted)
    adapted=adapted.replace('any type that implements `Default`, `Clone`, and `Debug`', 'any V type with default initialization, an independent `clone()` operation, and a string/debug representation')
    adapted=adapted.replace('any type that implements `Clone`, `Default`, and `Debug`', 'any V type with an independent `clone()` operation, default initialization, and a string/debug representation')
    adapted=adapted.replace('A trait for accessing', 'A generic contract for accessing')
    adapted=adapted.replace('Provides a trait for types', 'Provides a generic adapter for types')
    adapted=adapted.replace('The `Half` trait', 'The `half[T]` adapter')
    adapted=adapted.replace('A trait for checking', 'A generic contract for checking')
    adapted=adapted.replace('This trait provides a method', 'The `is_zero[T]` adapter provides a method')
    adapted=adapted.replace('`&self`','a borrowed V receiver').replace('`&mut self`','a `mut` V receiver')
    adapted=adapted.replace('gpui::','geometry.').replace('[`Bounds::union`]', '`Bounds.union`').replace('[`Window::set_rem_size`][set_rem_size]', 'the window adapter’s rem-size setting').replace('[set_rem_size]: crate::Window::set_rem_size', 'Window rem-size access is provided through RemSizeSource.rem_size.').replace('`self`', 'the receiver')
    if any(c['line']==1475 for c in comments):
        adapted+='\nTranslation note: the source implementation excludes the right and bottom edges; the V predicate preserves this half-open behavior.'
    if any(c['line']==1608 for c in comments):
        adapted+='\nTranslation note: map_size transforms the size, as the implementation does.'
    return adapted,examples

def record_comments(inv,functions,found):
    groups=[]
    for c in inv['comments']:
        if not groups or c['line']!=groups[-1][-1]['line']+1:groups.append([])
        groups[-1].append(c)
    clean={}
    for path in (ROOT/'modules/gpui/geometry').glob('*.v'):
        if path.name=='source_comments.v':continue
        text=path.read_text()
        if path.name in ['serde.v', 'serde_test.v', 'derives.v']:continue
        text=re.sub(r'// BEGIN GENERATED GEOMETRY DOCS\b.*?// END GENERATED GEOMETRY DOCS\n', '',text,flags=re.S)
        clean[str(path.relative_to(ROOT))]=text
    positions={}
    rx=re.compile(r'^(?:pub\s+)?fn\s+(?:\(([^\n]*?)\)\s+)?(?:(\w+)\.)?(\w+)(?:\[[^\n]*?\])?\(',re.M)
    for file,text in clean.items():
        for m in rx.finditer(text):
            receiver=m[1].split('[',1)[0].split()[-1].lstrip('&') if m[1] else m[2]
            symbol=(receiver+'.' if receiver else '')+m[3]
            positions[symbol]=(file,m.start())
    additions={};records=[];examples=[];ledger=['// SPDX-License-Identifier: Apache-2.0','// Exact upstream comments for audit; adapted V documentation accompanies implementations.','module geometry','']
    for group in groups:
        line=group[0]['line']
        candidates=[f for f in functions if f['source_line']<=line<=f['end_line']]
        if candidates:f=min(candidates,key=lambda f:f['end_line']-f['source_line'])
        else:f=next((f for f in functions if f['source_line']>=line),functions[-1])
        symbol=f['v_symbols'][0];file,position=positions[symbol]
        adapted,snippets=adapt_group(group)
        for snippet in snippets:examples.append((line,snippet))
        block='// BEGIN GENERATED GEOMETRY DOCS '+str(line)+'\n'+'\n'.join('// '+x if x else '//' for x in adapted.splitlines())+'\n// END GENERATED GEOMETRY DOCS\n'
        additions.setdefault(file,{}).setdefault(position,[]).append(block)
        for comment in group:
            index=len(records)+1;marker=f"geometry.rs:L{comment['line']}:C{index:04d}"
            ledger+=['// '+marker]+['// '+part for part in comment['text'].splitlines()]+['']
            records.append({'source_line':comment['line'],'text':comment['text'],'marker':marker,'v_file':'geometry/source_comments.v',
                'implementation_symbols':[symbol],'translated_comment':block.strip(),'translated_v_file':file})
    for file,text in clean.items():
        for position,blocks in sorted(additions.get(file,{}).items(),reverse=True):text=text[:position]+''.join(blocks)+text[position:]
        target=repo_path(ROOT, file)
        if target.read_text()!=text:target.write_text(text)
    (ROOT/'modules/gpui/geometry/source_comments.v').write_text('\n'.join(ledger))
    # These are translated API examples, not the excluded upstream test module.
    test=['// SPDX-License-Identifier: Apache-2.0','// vtest vflags: -ownership','// Executable V translations of the production API documentation examples.','module geometry','']
    for index,(line,snippet) in enumerate(examples,1):
        test+= [f'// Upstream documentation starting at geometry.rs:{line}.',f'fn test_api_example_{index:02d}() {{']+['\t'+s if s else '' for s in snippet.splitlines()]+['}','']
    (ROOT/'modules/gpui/geometry/api_examples_test.v').write_text('\n'.join(test))
    print(f'Preserved {len(records)} comments and translated {len(examples)} API examples.')
    return records
