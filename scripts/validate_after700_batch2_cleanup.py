import hashlib, json, os, pathlib, re, subprocess, sys, time
root = pathlib.Path.cwd()
module = sys.argv[1]
compiler = (root / 'build/toolchain/v/v3_ownership').resolve()
output = root / 'build' / (module + '_heap_validation.json')
build = root / 'build/cleanup_validation' / module
build.mkdir(parents=True, exist_ok=True)
(build / 'tmp').mkdir(exist_ok=True)
env = os.environ.copy()
for name in ['VFLAGS', 'VCFLAGS', 'CFLAGS', 'CPPFLAGS', 'LDFLAGS', 'VTEST_ONLY_FN', 'VTEST_SHOW_ASSERTS', 'V_CHECK_INSTANCES_IN_BUILD', 'V_CHECK_SELECTED_FILES_ONLY', 'V_DIAGNOSTICS_SERVER']:
    env[name] = ''
env.update(TMPDIR=str(build / 'tmp'), V_SKIP_VVMRC='1', ASAN_OPTIONS='detect_leaks=0', UBSAN_OPTIONS='halt_on_error=1:print_stacktrace=1')
flags = ['-ownership', '-nocache', '-b', 'c', '-cc', 'gcc', '-gc', 'none', '-no-parallel', '-W', '-no-skip-unused', '-keepc', '-d', 'track_heap']
def sha(path): return hashlib.sha256(path.read_bytes()).hexdigest()
def fingerprints():
    paths = sorted(p for p in (root / module).rglob('*') if p.is_file())
    paths += [root / 'docs' / (module + '_translation.json'), root / 'docs' / (module + '.md')]
    return {str(p.relative_to(root)): sha(p) for p in paths}
initial = fingerprints()
revision = subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--quiet'], check=True)
subprocess.run(['git', '-C', str(compiler.parent), 'diff', '--cached', '--quiet'], check=True)
report = dict(status='in_progress', module=module, compiler_revision=revision, compiler_executable_sha256=sha(compiler), compiler_unmodified=True, execution_model='fresh_execution', flags=flags, source_fingerprints=initial, tests=[], validation_script_sha256=sha(pathlib.Path(__file__)))
started=time.monotonic()
def save(): output.write_text(json.dumps(report, indent=2)+'\n')
def run(command, label):
    p=subprocess.run(command, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (build / (label+'.log')).write_text(p.stdout)
    record=dict(label=label, command=command, exit_code=p.returncode)
    report['tests'].append(record)
    if p.returncode or re.search(r'AddressSanitizer|LeakSanitizer|runtime error:|Left value \(len:', p.stdout):
        report['status']='failed'; record['output']=p.stdout[-6000:]; save(); raise RuntimeError(label+' failed: '+p.stdout[-6000:])
    record['status']='passed'; save()
for sanitized in (False, True):
    name='sanitized' if sanitized else 'normal'
    executable=build / name
    extra=['-cflags','-fsanitize=address,undefined -fno-omit-frame-pointer','-ldflags','-fsanitize=address,undefined'] if sanitized else []
    run([str(compiler), *flags, *extra, '-o', str(executable), str(root / module / 'cleanup_test.v')], name+'_compile')
    run([str(executable)], name+'_run')
    executable.unlink()
assert initial == fingerprints(), 'sources changed during cleanup validation'
assert report['compiler_executable_sha256'] == sha(compiler), 'compiler changed during validation'
assert revision == subprocess.check_output(['git', '-C', str(compiler.parent), 'rev-parse', 'HEAD'], text=True).strip()
report.update(status='passed', heap_release_checks='every measured scope performed allocations and returned to zero live tracked allocations', sanitizers='ASan/UBSan passed; LSAN disabled, explicit per-scope release tracking enabled', elapsed_seconds=round(time.monotonic()-started,3))
save()
print(json.dumps({k:report[k] for k in ['module','status','elapsed_seconds']}))
