#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
V_COMPILER="${V_COMPILER:-v}"
mkdir -p build/utilpaths build/tmp
export TMPDIR="${TMPDIR:-$PWD/build/tmp}"
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/utilpaths/behavior modules/foundation/utilpaths/util_paths_test.v > build/utilpaths/behavior_compile.log 2>&1
./build/utilpaths/behavior > build/utilpaths/behavior_run.log 2>&1
cat build/utilpaths/behavior_run.log
if grep -Eq 'double .*free|AddressSanitizer|runtime error:' build/utilpaths/behavior_run.log; then exit 1; fi
printf 'utilpaths behavior regressions passed\n'

# Differential oracle for the manually lowered ROW_COL_CAPTURE_REGEX. Python's
# regex engine runs the exact pinned expression independently of the V parser.
cat > build/utilpaths/position_oracle.v <<'V_ORACLE'
module main
import modules.foundation.utilpaths
import json2
import os
fn main() {
 lines := os.read_lines(os.args[1]) or { panic(err) }
 for line in lines {
  input := json2.decode[string](line, strict: true) or { panic(err) }
  parsed := utilpaths.parse_position(&input, .unix, utilpaths.UnicodeHooks{is_decimal_digit: decimal})
  output := utilpaths.position_serialize(&parsed) or { panic(err) }
  println(output)
 }
}

fn decimal(r rune) bool { return r >= `٠` && r <= `٩` }
V_ORACLE
"$V_COMPILER" -ownership -enable-globals -nocache -no-parallel -path "$PWD|@vlib|@vmodules" -o build/utilpaths/position_oracle build/utilpaths/position_oracle.v > build/utilpaths/oracle_compile.log 2>&1
python3 - <<'PY_ORACLE'
import itertools,json,re,subprocess,hashlib
from pathlib import Path
root=Path.cwd()
pattern='(?xs)\n    ([^\\(]+)\\:(?:\n        \\((\\d+)[,:](\\d+)\\) # filename:(row,column), filename:(row:column)\n        |\n        \\((\\d+)\\)()     # filename:(row)\n    )\n    |\n    ([^\\(]+)(?:\n        \\((\\d+)[,:](\\d+)\\) # filename(row,column), filename(row:column)\n        |\n        \\((\\d+)\\)()     # filename(row)\n    )\n    \\:*$\n    |\n    (.+?)(?:\n        \\:+(\\d+)\\:(\\d+)\\:*$  # filename:row:column\n        |\n        \\:+(\\d+)\\:*()$       # filename:row\n        |\n        \\:+()()$\n    )'
regex=re.compile(pattern)
def number(s):
 if s.startswith('+'):s=s[1:]
 return int(s) if s and all('0'<=c<='9' for c in s) and int(s)<=4294967295 else None
def filename(s):
 parts=[part for part in s.split('/') if part and part!='.']
 return None if not parts or parts[-1]=='..' else parts[-1]
def replace(s,name,new):return s[:s.rfind(name)]+new
white='\t\n\v\f\r \x85\xa0\u1680'+''.join(map(chr,range(0x2000,0x200b)))+'\u2028\u2029\u202f\u205f\u3000'
def reference(s):
 trimmed=s.strip(white);name=filename(trimmed)
 if not name:return dict(path=s,row=None,column=None)
 capture=regex.search(name)
 if capture:
  indexes=[i for i,g in enumerate(capture.groups(),1) if g is not None]
  _,row,col=[capture[i] for i in indexes]
  return dict(path=replace(trimmed,name,name[:capture.end(indexes[0])]),row=number(row),column=number(col))
 name=filename(s)
 if not name:return dict(path=s,row=None,column=None)
 parts=name.rsplit(':',2)
 if len(parts)>=2:
  row=number(parts[1])
  if row is not None:return dict(path=replace(s,name,parts[0]),row=row,column=number(parts[2]) if len(parts)>2 else None)
 return dict(path=s,row=None,column=None)
prefixes=['f','x:y','a(b).rs','a(b(c).rs','(name',':','😀.rs','a\nname','parent//a(b).rs','p/.','p/..',' file ']
suffixes=[':1',':1:2',':1::2',':1:2:3',':',':0',':4294967296:2',':+12:in',':bad:3',':(1)',':(1,2)',':(1:2)','(1)','(1,2)','(1:2)','((1))',':(1):x',':(1,2)-(3,4)',':٠١:2','(٠١,2)',':::123x',':١x']
tails=['',':','::','/','/.',' trailing','\n','\u2003']
inputs=list(dict.fromkeys(a+b+c for a,b,c in itertools.product(prefixes,suffixes,tails)))
inputs+=['','/','..','.', ' parent/file.rs:4:in ','\u2003file:4:5\u00a0']
infile=root/'build/utilpaths/oracle_inputs.jsonl';infile.write_text(''.join(json.dumps(s,ensure_ascii=False)+'\n' for s in inputs))
run=subprocess.run([str(root/'build/utilpaths/position_oracle'),str(infile)],text=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE)
(root/'build/utilpaths/oracle_stderr.log').write_text(run.stderr)
assert run.returncode==0,run.stderr
lines=run.stdout.splitlines();assert len(lines)==len(inputs),(len(lines),len(inputs),run.stdout[:200])
failures=[]
for s,out in zip(inputs,lines):
 actual=json.loads(out);want=reference(s)
 if actual!=want:failures.append(dict(input=s,expected=want,actual=actual))
record=dict(cases=len(inputs),all_passed=not failures,source_sha256='f7ba910428c32de4eb4c16d05ccfc353e4d8d6d0e520578eaa6aabe7d343b779',regex=pattern,oracle='Python re applied to exact source regex plus source fallback control flow; Unix filename semantics; generated Unicode-Nd subset Arabic-Indic.',fixture_sha256=hashlib.sha256(infile.read_bytes()).hexdigest(),failures=failures)
report_path = root / "build/validation" / 'util_paths_differential_validation.json'
report_path.parent.mkdir(parents=True, exist_ok=True)
report_path.write_text(json.dumps(record,indent=2,ensure_ascii=False)+'\n')
print(json.dumps(dict(cases=len(inputs),failures=len(failures),first=failures[:5]),ensure_ascii=False))
raise SystemExit(bool(failures))
PY_ORACLE
