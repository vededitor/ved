#!/usr/bin/env python3
"""Translate the pinned repetitive color-field tables; reject unknown expressions."""
import hashlib
import json
from pathlib import Path
import re
import sys
from source_inventory import inventory, mask_rust

ROOT = Path(__file__).resolve().parents[1]
source = Path(sys.argv[1]) / 'crates/theme_settings/src/schema.rs'
raw = source.read_bytes()
assert hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest() == next(
    row['source_blob'] for row in json.loads((ROOT/'translations/reports/top400_after300_batch2_selection.json').read_text())['modules'] if row['module']=='themeschema')
text = raw.decode()
data = inventory(source, True, True, True, True)
production = '\n'.join(text.splitlines()[:913])

def record_body(name):
    start = re.search(r'(?m)^    ' + re.escape(name) + r' \{', production).end()
    code, _ = mask_rust(production)
    depth, end = 1, start
    while depth:
        if code[end] == '{': depth += 1
        if code[end] == '}': depth -= 1
        end += 1
    return production[start:end-1]

def fields(body):
    code, _ = mask_rust(body)
    start, nesting, result = 0, 0, []
    for i, char in enumerate(code):
        if char in '({[': nesting += 1
        elif char in ')}]': nesting -= 1
        elif char == ',' and nesting == 0:
            item = re.sub(r'#\[[^\]]*\]', '', body[start:i]).strip()
            if item:
                key, sep, value = item.partition(':')
                result.append((key.strip(), re.sub(r'\s+', '', value) if sep else key.strip()))
            start = i + 1
    return result

status = fields(record_body('StatusColorsRefinement'))
theme = fields(record_body('ThemeColorsRefinement'))
assert len(status) == 42 and len(theme) == 144, (len(status), len(theme))
inputs = list(dict.fromkeys(re.findall(r'this\s*\.\s*(\w+)', production[production.index('pub fn theme_colors_refinement'):production.index('fn ensure_non_opaque')])))
header = '// SPDX-License-Identifier: GPL-3.0-or-later\nmodule themeschema\n\n'
types = header + '// Typed settings/theme field adapters, in pinned source order.\n'
for name, names, kind, owned in [('StatusColorsContent',[key for key,_ in status],'?string',True),
    ('StatusColorsRefinement',[key for key,_ in status],'?Hsla',False),
    ('ThemeColorsContent',inputs,'?string',True),('ThemeColorsRefinement',[key for key,_ in theme],'?Hsla',False)]:
    types += 'pub struct ' + name + (' implements Owned, IClone' if owned else '') + ' {\npub mut:\n'
    types += ''.join('\t'+field+' '+kind+'\n' for field in names) + '}\n\n'

def option(owner, field):
    return f'if text := {owner}.{field} {{ parsed_color(&text) }} else {{ none }}'

def translated(expr):
    match = re.fullmatch(r'(this|colors)\.(\w+)\.as_ref\(\)\.and_then\(\|color\|try_parse_color\(color\)\.ok\(\)\)(.*)', expr)
    if match:
        owner, field, tail = match.groups()
        value = option(owner, field)
        if not tail: return value
        fallback = None
        if tail.startswith('.or(') and tail.endswith(')'):
            rest = tail[4:-1]
            if re.fullmatch(r'(?:status_colors\.)?\w+', rest): fallback = rest
            mapped = re.fullmatch(r'(\w+)\.map\((ensure_non_opaque|ensure_opaque)\)', rest)
            if mapped: fallback = f'{mapped[2]}_option({mapped[1]})'
            if rest == 'panel_background.zip(element_hover).map(|(panel_bg,hover_bg)|panel_bg.blend(hover_bg)).map(ensure_opaque)':
                fallback = 'overlay_hover(panel_background, element_hover)'
        opacity = re.fullmatch(r'\.or_else\(\|\|(\w+)\.map\(\|c\|c\.opacity\((\w+)\)\)\)', tail)
        if opacity: fallback = f'opacity_option({opacity[1]}, {opacity[2]})'
        assert fallback is not None, expr
        return f'first_color({value}, {fallback})'
    preferred = re.fullmatch(r'this\.(\w+)\.as_ref\(\)\.or\(this\.(\w+)\.as_ref\(\)\)\.and_then\(\|color\|try_parse_color\(color\)\.ok\(\)\)', expr)
    if preferred: return f'if text := this.{preferred[1]} {{ parsed_color(&text) }} else {{ {option("this", preferred[2])} }}'
    assert re.fullmatch(r'\w+', expr), expr
    return expr

implementation = header + 'pub fn status_colors_refinement(colors &StatusColorsContent) StatusColorsRefinement {\n\treturn StatusColorsRefinement{\n'
implementation += ''.join(f'\t\t{key}: {translated(value)}\n' for key,value in status) + '\t}\n}\n\n'
implementation += 'pub fn theme_colors_refinement(this &ThemeColorsContent, status_colors &StatusColorsRefinement, is_light bool) ThemeColorsRefinement {\n'
for field in ['border','editor_document_highlight_read_background','scrollbar_thumb_hover_background','scrollbar_thumb_border','element_hover','panel_background','search_match_background']:
    implementation += f'\t{field} := {option("this", field)}\n'
implementation += '\t// Invalid preferred values fall back here; conflict markers choose text before parsing below.\n'
implementation += f'\tscrollbar_thumb_background := first_color({option("this", "scrollbar_thumb_background")}, {option("this", "deprecated_scrollbar_thumb_background")})\n'
for name, fallback in [('scrollbar_thumb_active_background','scrollbar_thumb_background'),('search_active_match_background','search_match_background'),('version_control_added','status_colors.created'),('version_control_deleted','status_colors.deleted')]:
    implementation += f'\t{name} := first_color({option("this", name)}, {fallback})\n'
implementation += '\thunk_fill := if is_light { f32(0.16) } else { f32(0.12) }\n\thunk_hollow_bg := if is_light { f32(0.08) } else { f32(0.06) }\n\thunk_hollow_border := if is_light { f32(0.48) } else { f32(0.36) }\n\treturn ThemeColorsRefinement{\n'
implementation += ''.join(f'\t\t{key}: {translated(value)}\n' for key,value in theme) + '\t}\n}\n'
module = ROOT/'modules/theme/themeschema'; module.mkdir(exist_ok=True)
(module/'color_fields.v').write_text(types)
(module/'refinement.v').write_text(implementation)
comments = [c for c in data['comments'] if c['line'] <= 913]
(module/'source_comments.v').write_text(header+'// Original production comments retained by source line.\n'+''.join(f'// Rust line {c["line"]}\n'+c['text']+'\n' for c in comments))
mapping = {'syntax_overrides':('syntax.v','syntax_overrides'),'status_colors_refinement':('refinement.v','status_colors_refinement'),'theme_colors_refinement':('refinement.v','theme_colors_refinement'),'ensure_non_opaque':('color.v','ensure_non_opaque'),'ensure_opaque':('color.v','ensure_opaque'),'try_parse_color':('color.v','try_parse_color')}
spec = dict(rank=345,module='themeschema',source_path='crates/theme_settings/src/schema.rs',source_revision='1ee5d079e0c70319134f3579db345be210b808bb',source_blob=hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest(),production_ranges=[[1,913]],excluded_inline_test_modules=[dict(start_line=914,end_line=1110)],functions=[dict(source_line=f['source_line'],rust=f['rust_name'],file='themeschema/'+mapping[f['rust_name']][0],symbols=[mapping[f['rust_name']][1]]) for f in data['functions'] if not f['test_only']],comments=[dict(source_line=c['line'],text=c['text']) for c in comments])
(ROOT/'translations/mappings/theme/themeschema_translation.json').write_text(json.dumps(spec,indent=2)+'\n')
print(dict(status_fields=len(status),theme_fields=len(theme),input_fields=len(inputs),production_functions=len(spec['functions']),comments=len(comments)))
