#!/usr/bin/env python3
"""Compile retained ownership use and reject moves of binaries, hosts, and package names."""
from pathlib import Path
import os, re, subprocess, json
root=Path(__file__).resolve().parents[1]
out=root/'build/rust_language/ownership'
out.mkdir(parents=True, exist_ok=True)
compiler=os.environ.get('V_COMPILER','v')
flags=['-ownership','-gc','none','-cc','gcc','-cflags','-pipe','-nocache','-no-parallel']
records=[]
for fixture in sorted((root/'modules/language/languages/rustlang/ownership_fixtures').glob('*.v.txt')):
    target=out/fixture.name.removesuffix('.txt')
    target.write_text(fixture.read_text())
    command=[compiler,*flags,'-o',str(target.with_suffix('')),str(target)]
    result=subprocess.run(command,cwd=root,text=True,capture_output=True)
    (out/(fixture.stem+'.log')).write_text(result.stdout+result.stderr)
    positive=fixture.name=='positive.v.txt'
    if positive:
        assert result.returncode==0, result.stdout+result.stderr
        subprocess.run([str(target.with_suffix(''))],check=True,cwd=root)
    else:
        assert result.returncode!=0, f'{fixture.name}: incorrectly accepted'
        assert re.search(r'error:[^\\n]*(?:use of moved|cannot move|cannot return a reference|outlive|borrowed|borrow|local storage|lifetime)',result.stdout+result.stderr,re.I), result.stdout+result.stderr
    records.append({'fixture':fixture.name,'expected':'compile_and_run' if positive else 'ownership_rejection','compiler_exit':result.returncode,'passed':True})
    print(f'{fixture.name}: expected ownership result verified')
(out/'results.json').write_text(json.dumps(records,indent=2)+'\n')
