#!/usr/bin/env python3
"""Compile rank-39 behavior, native-runtime lifetime and ownership rejection probes."""
from repository_layout import validation_output
from pathlib import Path
import hashlib,json,os,re,shutil,subprocess
ROOT=Path(__file__).resolve().parents[1]
BUILD=ROOT/'build/message_editor/ownership';BUILD.mkdir(parents=True,exist_ok=True)
TMP=BUILD/'tmp';TMP.mkdir(exist_ok=True)
ENV={**os.environ,'TMPDIR':str(TMP)}
COMPILER=os.environ.get('V_COMPILER','v')
FLAGS=['-ownership','-gc','none','-cc','gcc','-cflags','-pipe','-enable-globals','-nocache','-no-parallel','-path',str(ROOT)+'|@vlib|@vmodules']
def run(name,args):
    result=subprocess.run([COMPILER,*FLAGS,*args],cwd=ROOT,env=ENV,capture_output=True,text=True,timeout=240)
    output=result.stdout+result.stderr;(BUILD/(name+'.log')).write_text(output)
    return result,output
negative=[]
for name,diagnostic in [('capabilities_move','use of moved value'),('shared_move','use of moved value'),('handle_move','use of moved value'),('task_move','use of moved value'),('host_move','use of moved value'),('catalog_snapshot_move','use of moved value')]:
    source=ROOT/'modules/agent/messageeditor/ownership_fixtures'/(name+'.v.txt');target=BUILD/(name+'.v');target.write_bytes(source.read_bytes())
    line=next(i for i,text in enumerate(target.read_text().splitlines(),1) if 'expected ownership error' in text)
    result,output=run(name,['-check','-no-skip-unused',str(target)])
    errors=re.findall(r'^.*?:\d+:\d+: error:.*$',output,re.M)
    assert result.returncode!=0 and errors and all(re.search(':'+str(line)+r':\d+: error: '+diagnostic,e) for e in errors),(name,output)
    negative.append({'fixture':str(source.relative_to(ROOT)),'line':line,'expected_diagnostic':diagnostic,'status':'rejected_at_expected_line','exit_code':result.returncode,'source_sha256':hashlib.sha256(source.read_bytes()).hexdigest()})
    print(name+': rejected at expected line',flush=True)
gap_source=ROOT/'modules/agent/messageeditor/ownership_fixtures/returned_array_borrow_gap.v.txt'
gap_directory=BUILD/'borrow_gap_module';gap_directory.mkdir(exist_ok=True)
for production in (ROOT/'modules/agent/messageeditor').glob('*.v'):shutil.copyfile(production,gap_directory/production.name)
shutil.copyfile(gap_source,gap_directory/'borrow_gap.v')
gap_result,gap_output=run('returned_array_borrow_gap',['-check','-no-skip-unused','-shared',str(gap_directory)])
if gap_result.returncode!=0:assert re.search(r'error: (?:cannot move|use of moved)',gap_output),gap_output
gap={'fixture':str(gap_source.relative_to(ROOT)),'status':'accepted_compiler_gap' if gap_result.returncode==0 else 'rejected_by_newer_compiler','exit_code':gap_result.returncode,'mitigation':'Production getters return independently owned catalog snapshots and copy scalar capabilities; no returned catalog reference can outlive its source.'}
print('returned-array borrow design: '+gap['status'],flush=True)
result,output=run('whole_module',['-no-skip-unused','-shared','-o',str(BUILD/'messageeditor.so'),str(ROOT/'modules/agent/messageeditor')])
assert result.returncode==0,output
binary=BUILD/'behavior'
result,output=run('behavior_build',['-o',str(binary),str(ROOT/'examples/message_editor')]);assert result.returncode==0,output
executed=subprocess.run([str(binary)],cwd=ROOT,env=ENV,capture_output=True,text=True,timeout=30)
output=executed.stdout+executed.stderr;(BUILD/'behavior.log').write_text(output)
assert executed.returncode==0,output
assert 'messageeditor: capability, command, content, paste, continuation and ownership checks passed' in output,output
assert 'messageeditor: temporary weak upgrades, nested requests and deferred callback lifetimes passed' in output,output
assert not re.search(r'double[ -]free|double string\.free|AddressSanitizer|runtime error:',output,re.I),output
assert output.count('failed to decode image mention:')==4,output
print(output,end='',flush=True)
compiler=Path(shutil.which(COMPILER) or COMPILER).absolute()
revision=subprocess.run(['git','-C',str(compiler.parent),'rev-parse','HEAD'],capture_output=True,text=True)
report={'compiler_source_commit':revision.stdout.strip(),'compiler_binary_sha256':hashlib.sha256(compiler.read_bytes()).hexdigest(),'flags':FLAGS,'whole_module':{'compiled':True,'all_declarations':True,'flags':['-no-skip-unused','-shared']},'verified_ownership_rejections':negative,'compiler_reference_probe':gap,'positive_control':{'compiled':True,'executed':True,'exit_code':executed.returncode,'output':output.strip(),'binary_sha256':hashlib.sha256(binary.read_bytes()).hexdigest()},'coverage':['ACP variant filtering and capability updates shared through Arc/RwLock','direct names, global skill scope, last-colon qualification and error lists','embedded/link context, unresolved creases, Unicode whitespace and UTF-8 mention ranges','balanced nested brackets and parentheses, strict padded base64 and decode diagnostics','partial selection and line-expanded mention serialization','constructor options, hints, newest-selection read-only input events and CRLF/lone-CR normalization','snapshot-before-await validation with snapshot-after-await message construction','first successfully decoded clipboard metadata including empty lists, bitmap deduplication, file resolution, sequential insertion and worktree lease release','Weak upgrades fail after final entity owner and an exported native resource retains its runtime after Host drops','repeated completion callbacks preserve strong counts, deferred callback clones retain their target until consumed','temporary weak upgrades release across successful insertion, empty/missing metadata, missing repository and native error returns','NativeRequest consumes nested owners on success and errors; native-handle loops release language, image, tracked-buffer and mention owners; readiness sender drops before branch confirmation'],'cleanup_adaptations':'Verified generated-C omissions are covered by explicit request consumption, idempotent temporary-owner drop/defer, indexed borrowing of native handles, destructive subscription transfer, explicit readiness-sender release, and lifecycle resource-count assertions. The free optional-return project-path helper already emitted correct cleanup and is regression-tested unchanged.','limitations':'Native GPUI/editor/project/MentionSet services are injected adapters. Checks establish selected-file behavior and ownership boundaries, not a running Zed UI.'}
(validation_output(ROOT, 'message_editor_ownership_validation.json')).write_text(json.dumps(report,indent=2)+'\n')
