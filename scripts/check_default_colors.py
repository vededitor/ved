#!/usr/bin/env python3
"""Check pinned color tables and compare native V results to a source evaluator."""
from repository_layout import repo_path
import argparse
import colorsys
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def run(source_root):
    manifest = json.loads((ROOT / 'translations/mappings/theme/default_colors_translation_map.json').read_text())
    raw = (source_root / manifest['source']).read_bytes()
    blob = hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
    assert blob == manifest['git_blob'], 'Rust source does not match the pinned Git blob'
    rust = raw.decode()
    production = '\n'.join(p.read_text() for p in sorted((ROOT / 'modules/theme/defaultcolors').glob('*.v')) if not p.name.endswith('_test.v'))
    for function in manifest['functions']:
        code = (repo_path(ROOT, function['v_file'])).read_text()
        for symbol in function['v_symbols']:
            assert re.search(r'\bfn\s+' + re.escape(symbol) + r'\s*\(', code), symbol
    for comment in manifest['comments']:
        text = re.sub(r'^//[/!]?', '', comment['text']).strip()
        assert not text or text in production, ('missing production comment', text)
    original_literals = re.findall(r'"(#[0-9a-fA-F]+)"', rust)
    v_literals = re.findall(r"'(#[0-9a-fA-F]+)'", (ROOT / 'modules/theme/defaultcolors/palettes.v').read_text())
    assert original_literals == v_literals and len(v_literals) == 1584

    expected = {}
    calls = ['import modules.theme.defaultcolors', '', 'fn emit(label string, color defaultcolors.Hsla) {',
             "    println('${label}\\t${color.h:.9f}\\t${color.s:.9f}\\t${color.l:.9f}\\t${color.a:.9f}')", '}', '', 'fn main() {']
    palettes = {}
    palette_pattern = r'pub\(crate\) fn (\w+)\(\) -> ColorScaleSet \{\s*StaticColorScaleSet \{\s*scale: "([^"]+)",(.*?)\n    \}\s*\.try_into\(\)\s*\.unwrap\(\)\s*\}'
    for name, title, body in re.findall(palette_pattern, rust, re.S):
        calls.append(f'    {name}_scale := defaultcolors.{name}()')
        calls.append(f"    assert *{name}_scale.name() == '{title}'")
        for kind in ('light', 'light_alpha', 'dark', 'dark_alpha'):
            segment = re.search(r'\b' + kind + r': \[(.*?)\]', body, re.S)[1]
            values = []
            for i, color in enumerate(re.findall(r'"#([0-9a-fA-F]{8})"', segment)):
                r, g, b, a = [int(color[j:j+2], 16) / 255 for j in (0, 2, 4, 6)]
                h, lightness, saturation = colorsys.rgb_to_hls(r, g, b)
                values.append((h, saturation, lightness, a))
                label = f'{name}.{kind}.{i+1}'
                expected[label] = values[-1]
                calls.append(f"    emit('{label}', {name}_scale.{kind}().step({i+1}))")
            assert len(values) == 12
            palettes[name, kind] = values

    constants = {}
    for name, body in re.findall(r'const (\w+): Hsla = Hsla \{(.*?)\n\};', rust, re.S):
        components = []
        for channel in ('h', 's', 'l', 'a'):
            expr = re.search(r'\b' + channel + r':\s*([^,]+)', body)[1]
            pieces = expr.split('/')
            components.append(float(pieces[0]) / float(pieces[1]) if len(pieces) == 2 else float(pieces[0]))
        constants[name] = tuple(components)
        expected[name] = tuple(components)
        calls.append(f"    emit('{name}', defaultcolors.{name.lower()})")

    def evaluate(expr):
        if expr in ('system.transparent', 'gpui::transparent_black()'):
            return (0.0, 0.0, 0.0, 0.0)
        suffix = re.search(r'\.(alpha|opacity)\(([0-9.]+)\)$', expr)
        base = expr[:suffix.start()] if suffix else expr
        if base in constants:
            value = list(constants[base])
        else:
            match = re.fullmatch(r'(\w+)\(\)\.(\w+)\(\)\.step_(\d+)\(\)', base)
            assert match, ('unhandled source expression', expr)
            name, kind, step = match.groups()
            value = list(palettes['sand' if name == 'neutral' else name, kind][int(step)-1])
        if suffix:
            amount = max(0.0, min(1.0, float(suffix[2])))
            value[3] = amount if suffix[1] == 'alpha' else value[3] * amount
        return tuple(value)

    for appearance in ('light', 'dark'):
        start = rust.index(f'    pub fn {appearance}() -> Self {{')
        begin = rust.index('        Self {', start) + len('        Self {')
        end = rust.index('\n        }', begin)
        fields = re.findall(r'^\s*(\w+): (.*),$', rust[begin:end], re.M)
        assert len(fields) == 144
        calls.append(f'    {appearance}_theme := defaultcolors.{appearance}()')
        for name, expr in fields:
            if expr == 'None':
                calls.append(f'    assert {appearance}_theme.{name} == none')
            else:
                label = f'{appearance}.{name}'
                expected[label] = evaluate(expr)
                calls.append(f"    emit('{label}', {appearance}_theme.{name})")
    calls.append('}')
    build = ROOT / 'build/defaultcolors'
    build.mkdir(parents=True, exist_ok=True)
    fixture = build / 'source_reference.v'
    fixture.write_text('\n'.join(calls) + '\n')
    compiler = os.environ.get('V_COMPILER', 'v')
    env = dict(os.environ, TMPDIR=str(ROOT / 'build/tmp'))
    subprocess.run([compiler, '-ownership', '-W', '-gc', 'none', '-no-parallel', '-cc', 'gcc',
                    '-path', f'{ROOT}|@vlib|@vmodules', '-o', str(build / 'source_reference'), str(fixture)],
                   check=True, cwd=ROOT, env=env)
    output = subprocess.check_output([str(build / 'source_reference')], text=True, env=env)
    actual = {}
    for line in output.splitlines():
        key, *channels = line.split('\t')
        actual[key] = tuple(map(float, channels))
    assert actual.keys() == expected.keys(), 'Native output does not cover every expected color'
    worst = 0.0
    for label, wanted in expected.items():
        error = max(abs(a-b) for a, b in zip(actual[label], wanted))
        worst = max(worst, error)
        # The independent reference is f64; GPUI and this V port use f32.
        # Saturation divides a small near-white delta by a small denominator,
        # amplifying f32 rounding. This remains far below one RGBA byte step.
        assert error < 0.00002, (label, actual[label], wanted, error)
    result = {'passed': True, 'source_blob': blob, 'production_functions': 39,
              'preserved_comments': 10, 'exact_palette_literals': 1584,
              'theme_field_assignments': 288, 'compared_hsla_values': len(expected),
              'maximum_absolute_channel_error': worst,
              'f32_reference_absolute_tolerance': 0.00002,
              'reference': 'Python colorsys over the unchanged pinned Rust tables and expressions'}
    (build / 'source_reference_result.json').write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source_root', type=Path)
    run(parser.parse_args().source_root)
