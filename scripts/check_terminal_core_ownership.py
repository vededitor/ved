#!/usr/bin/env python3
"""Compile and execute rank-35 behavior, lifetime and ownership-boundary probes."""
from repository_layout import validation_output
from pathlib import Path
import hashlib,json,os,re,shutil,subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/terminal_core/ownership';BUILD.mkdir(parents=True,exist_ok=True)
TMP=BUILD/'tmp';TMP.mkdir(exist_ok=True)
ENV={**os.environ,'TMPDIR':str(TMP)}
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-W','-ownership','-gc','none','-cc','gcc','-cflags','-pipe','-enable-globals','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
def run(name,args,timeout=480):
 result=subprocess.run([COMPILER,*FLAGS,*args],cwd=ROOT,env=ENV,capture_output=True,text=True,timeout=timeout)
 output=result.stdout+result.stderr
 (BUILD/(name+'.log')).write_text(output)
 return result,output

def check_behavior():
 binary=BUILD/'behavior'
 result,output=run('behavior_build',['-o',str(binary),str(ROOT/'examples/terminal_core')]);assert result.returncode==0,output
 executed=subprocess.run([str(binary)],cwd=ROOT,env=ENV,capture_output=True,text=True,timeout=45)
 output=executed.stdout+executed.stderr;(BUILD/'behavior.log').write_text(output)
 assert executed.returncode==0,output
 expected='terminalcore: ANSI, Unicode commands, bounds, handshakes, CWD history, exits, resource release, gestures and subprocess checks passed'
 assert expected in output,output
 assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:',output,re.I),output
 print(output,end='',flush=True)
 return {'compiled':True,'executed':True,'exit_code':executed.returncode,'output':output.strip(),'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()}

behavior=check_behavior()
result,output=run('whole_module',['-no-skip-unused','-shared','-o',str(BUILD/'terminalcore.so'),str(ROOT/'modules/terminal/terminalcore')]);assert result.returncode==0,output
print('terminalcore: all production declarations compiled and linked with ownership',flush=True)
negative=[]
for name,diagnostic in [
 ('host_move','use of moved value'),('completion_move','use of moved value'),
 ('terminal_move','use of moved value'),('handler_move','use of moved value'),
 ('terminal_direct_borrow','cannot move')]:
 source=ROOT/'modules/terminal/terminalcore/ownership_fixtures'/(name+'.v.txt');target=BUILD/(name+'.v');target.write_bytes(source.read_bytes())
 line=next(i for i,text in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in text)
 result,output=run(name,['-check','-no-skip-unused',str(target)])
 errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
 assert result.returncode!=0 and errors and all(re.search(':'+str(line)+r':\d+: error:.*'+diagnostic,e) for e in errors),(name,output)
 negative.append({'fixture':str(source.relative_to(ROOT)),'line':line,'expected_diagnostic':diagnostic,'status':'rejected_at_expected_line','exit_code':result.returncode,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
 print(name+': rejected at expected line',flush=True)
registration_source=ROOT/'modules/terminal/terminalcore/ownership_fixtures/static_registration.v.txt'
registration_target=BUILD/'static_registration.v';registration_target.write_bytes(registration_source.read_bytes())
registration_line=next(i for i,text in enumerate(registration_target.read_text().splitlines(),1) if 'expected ownership error' in text)
registration_result,registration_output=run('static_registration',['-check','-no-skip-unused',str(registration_target)])
registration_diagnostics=re.findall(r'^.*?:\d+:\d+: (?:error|warning):.*$',registration_output,re.M)
assert registration_result.returncode!=0 and registration_diagnostics and all(re.search(':'+str(registration_line)+r':\d+: (?:error|warning):.*unsafe',line) for line in registration_diagnostics),registration_output
ordinary_registration=subprocess.run([COMPILER,*[flag for flag in FLAGS if flag!='-W'],'-check','-no-skip-unused',str(registration_target)],cwd=ROOT,env=ENV,capture_output=True,text=True,timeout=480)
ordinary_output=ordinary_registration.stdout+ordinary_registration.stderr
(BUILD/'static_registration_default.log').write_text(ordinary_output)
assert ordinary_registration.returncode==0 and 'warning:' in ordinary_output and 'unsafe' in ordinary_output,ordinary_output
registration={'fixture':str(registration_source.relative_to(ROOT)),'line':registration_line,'supported_flags_status':'rejected_with_W','supported_flags_exit_code':registration_result.returncode,'default_flags_status':'accepted_with_unsafe_warning','default_flags_exit_code':ordinary_registration.returncode,'mitigation':'The supported builds include -W so explicit unsafe registration is required; the default compiler warning alone is not an ownership rejection.'}
print('static registration: rejected with -W; default compiler only warns',flush=True)
gap_source=ROOT/'modules/terminal/terminalcore/ownership_fixtures/callback_escape_gap.v.txt';gap_target=BUILD/'callback_escape_gap.v';gap_target.write_bytes(gap_source.read_bytes())
result,output=run('callback_escape_gap',['-check','-no-skip-unused',str(gap_target)])
if result.returncode!=0:assert 'error:' in output and re.search(r'borrow|reference|local storage|capture',output),output
gap={'fixture':str(gap_source.relative_to(ROOT)),'status':'accepted_compiler_gap' if result.returncode==0 else 'rejected_by_newer_compiler','exit_code':result.returncode,'executed':False,'mitigation':'Production callbacks require a wrapper with private fields; only an explicitly unsafe constructor accepts static trampolines, while retained native state is owned by the Host runtime. Safe registration is negatively tested.'}
print('callback borrow escape: '+gap['status'],flush=True)
field_source=ROOT/'modules/terminal/terminalcore/ownership_fixtures/content_borrow_gap.v.txt';field_target=BUILD/'content_borrow_gap.v';field_target.write_bytes(field_source.read_bytes())
field_result,field_output=run('content_borrow_gap',['-check','-no-skip-unused',str(field_target)])
if field_result.returncode!=0:assert re.search(r'borrow|reference|local storage|moved',field_output),field_output
field_gap={'fixture':str(field_source.relative_to(ROOT)),'status':'accepted_compiler_gap' if field_result.returncode==0 else 'rejected_by_newer_compiler','exit_code':field_result.returncode,'executed':False,'mitigation':'Content, cell and task getters return independent owned snapshots; production has no public returned-field pointer factory.'}
print('returned-field borrow: '+field_gap['status'],flush=True)
compiler=Path(shutil.which(COMPILER) or COMPILER).absolute()
revision=subprocess.run(['git','-C',str(compiler.parent),'rev-parse','HEAD'],capture_output=True,text=True)
report={'compiler_source_commit':revision.stdout.strip(),'compiler_binary_sha256':hashlib.sha256(compiler.read_bytes()).hexdigest(),'flags':FLAGS,'whole_module':{'compiled':True,'all_declarations':True,'flags':['-no-skip-unused','-shared']},'verified_ownership_rejections':negative,'unsafe_registration_boundary':registration,'compiler_callback_probe':gap,'compiler_field_reference_probe':field_gap,'positive_control':behavior,'coverage':['ANSI foreground/background byte spans and plain carriage-return overwrites','Unicode White_Space trim, ASCII-only command normalization, script/interpreter detection','floating-point row tolerance, mouse bounds clipping and ANSI palette conversion','all shell startup-marker encodings exclude their contiguous echoed marker','startup marker, keyboard cancellation, timeout/exit paths and bounded completion channel refill/last-owner close','scrollback command boundaries, cap fallback, remote CWD suppression and saturating positions','interactive spawn failure versus keyboard-initiated exit; task status, summary and hide policy','idempotent live PTY release, parser buffer release and delayed process kill retaining metadata','generation filtering on display replacement, pointer jitter, suppressed link gestures and clipboard paste','subprocess stdout/stderr independent CRLF/parser state, EOF ordering and completion forwarding','all native release counters reach zero and eight Host runtimes release after deferred jobs, including PTY construction failure'],'limitations':'The deterministic native-contract fixture exercises translated behavior and ownership boundaries; Alacritty, real PTY/process IO and GPUI are external adapters. The full Zed editor is not built by this check.'}
(validation_output(ROOT, 'terminal_core_ownership_validation.json')).write_text(json.dumps(report,indent=2)+'\n')
