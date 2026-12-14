#!/usr/bin/env python3
"""Public API ownership checks: reject moved owners and escaping borrowed text."""
from repository_layout import validation_output
from pathlib import Path
import json
import os
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent.parent
PREFIX = '''module main
import modules.agent.edit_prediction.zetaprompt
fn make_input() zetaprompt.Zeta2PromptInput {
 return zetaprompt.Zeta2PromptInput{
  cursor_path: zetaprompt.shared_text('a.v')
  cursor_excerpt: zetaprompt.shared_text('owned text')
  cursor_offset_in_excerpt: 1
  excerpt_ranges: zetaprompt.ExcerptRanges{
   editable_350: zetaprompt.ByteRange{0,10}
   editable_350_context_150: zetaprompt.ByteRange{0,10}
  }
 }
}
'''
CASES = {
    'shared_owner_move': ('use of moved value', '''
fn consume(value zetaprompt.SharedText) { println(value.get().len) }
fn main() {
 value := zetaprompt.shared_text('owned')
 consume(value)
 println(value.get().len)
}
'''),
    'input_move': ('use of moved value', '''
fn consume(value zetaprompt.Zeta2PromptInput) { println(value.cursor_offset_in_excerpt) }
fn main() {
 input := make_input()
 consume(input)
 println(input.cursor_offset_in_excerpt)
}
'''),
    'arc_borrow_escape': ('cannot return a reference to local storage', '''
fn leak() &string {
 owner := zetaprompt.shared_text('owned')
 return owner.get()
}
fn main() { println(leak().len) }
'''),
    'resolved_borrow_escape': ('cannot return a reference to local storage', '''
fn leak() !&string {
 input := make_input()
 adapters := zetaprompt.Adapters{}
 region := zetaprompt.resolve_cursor_region(&input,.v0131_git_merge_markers_prefix,&adapters)!
 return region.context
}
fn main() { result := leak() or {panic(err)}; println(result.len) }
'''),
    'parsed_commands_borrow_escape': ('cannot return a reference to local storage', '''
fn leak() &string {
 output := '<|set|>0:61\nnew\n'.to_owned()
 parsed := zetaprompt.parse_edit_commands(&output)
 return parsed.source
}
fn main() { println(leak().len) }
'''),
    'clamped_borrow_escape': ('cannot return a reference to local storage', '''
fn leak() &string {
 text := 'line one\nline two\n'.to_owned()
 return zetaprompt.clamp_text_to_token_count(&text,3)
}
fn main() { println(leak().len) }
'''),
}

def main() -> int:
    compiler = os.environ.get('V_COMPILER','v')
    tmp = ROOT/'build'/'tmp'; tmp.mkdir(parents=True,exist_ok=True)
    records=[]
    with tempfile.TemporaryDirectory(prefix='zetaprompt-ownership-',dir=tmp) as directory:
        for name,(expected,body) in CASES.items():
            source=Path(directory)/(name+'.v')
            source.write_text(PREFIX+body)
            command=[compiler,'-ownership','-enable-globals','-nocache','-no-parallel','-check','-path',f'{ROOT}|@vlib|@vmodules',str(source)]
            result=subprocess.run(command,cwd=ROOT,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
            lines=result.stdout.splitlines()
            matched=any(source.name+':' in line and 'error: '+expected in line for line in lines)
            unrelated=any('error:' in line and source.name+':' not in line for line in lines)
            passed=result.returncode!=0 and matched and not unrelated
            records.append({'case':name,'expected':expected,'passed':passed,'exit_code':result.returncode,'diagnostics':result.stdout})
            print(('PASS ' if passed else 'FAIL ')+name+': '+expected)
            if not passed: print(result.stdout or 'Compiler accepted invalid program')
    path=validation_output(ROOT, 'zeta_prompt_ownership_validation.json')
    path.write_text(json.dumps({'compiler':Path(compiler).name,'checks':records,'passed':sum(r['passed'] for r in records),'total':len(records)},indent=2)+'\n')
    return 0 if all(r['passed'] for r in records) else 1

if __name__=='__main__':
    raise SystemExit(main())
