#!/usr/bin/env python3
"""Compile invalid ownership examples and run paired valid native controls.

Every negative case uses a public API from one of this batch's four modules.
--emit-only writes reviewable fixtures under build without invoking V. A negative
passes only when all error diagnostics name its own fixture and expected ownership
failure; a missing symbol or module/compiler error cannot count as a rejection.
"""
from pathlib import Path
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build" / "top200_after150_batch4" / "ownership"
MODULES = ["windowsplatform", "x11window", "macosplatform", "directxrenderer"]

CASES = {
    "windowsplatform_resource_move": ("windowsplatform", "use of moved value", """module main
import modules.platform.windows.windowsplatform
fn consume(value windowsplatform.NativeResource) { drop_owned(value) }
fn main() {
    owner := windowsplatform.NativeResource{}
    consume(owner)
    println(owner.id)
}
"""),
    "windowsplatform_handle_escape": ("windowsplatform", "cannot return a reference", """module main
import modules.platform.windows.windowsplatform
fn invalid() &windowsplatform.NativeHandle {
    owner := windowsplatform.new_object(windowsplatform.NativeResource{}, 7)
    return owner.native_handle()
}
fn main() { println(invalid().raw) }
"""),
    "x11window_resource_move": ("x11window", "use of moved value", """module main
import modules.platform.linux.x11.x11window
fn consume(value x11window.Resource) { drop_owned(value) }
fn main() {
    owner := x11window.Resource{id:7}
    consume(owner)
    println(owner.id)
}
"""),
    "x11window_state_escape": ("x11window", "cannot return a reference", """module main
import modules.platform.linux.x11.x11window
fn invalid(owner &x11window.WindowPtr) &x11window.WindowState {
    view := owner.view()
    return view.state()
}
fn main() {
    window := x11window.X11Window{}
    owner := window.state_ptr()
    _ = invalid(&owner)
}
"""),
    "macosplatform_resource_move": ("macosplatform", "use of moved value", """module main
import modules.platform.macos.macosplatform
fn consume(value macosplatform.Resource) { drop_owned(value) }
fn main() {
    owner := macosplatform.Resource{id:7}
    consume(owner)
    println(owner.id)
}
"""),
    "macosplatform_ivar_escape": ("macosplatform", "cannot return a reference", """module main
import modules.platform.macos.macosplatform
fn invalid(platform &macosplatform.Platform) &macosplatform.IvarInfo {
    owner := macosplatform.PlatformObject{ivar:macosplatform.IvarInfo{exists:true, encoding:'^v'.to_owned(), encoding_is_pointer:true},platform:platform.downgrade()}
    return macosplatform.mac_platform_ivar(&owner)
}
fn main() {
    host := macosplatform.Host{}
    platform := macosplatform.new_platform(true,macosplatform.build_classes(host),host)
    println(invalid(&platform).encoding)
}
"""),
    "directxrenderer_resource_move": ("directxrenderer", "use of moved value", """module main
import modules.platform.windows.directxrenderer
fn consume(value directxrenderer.NativeResource) { drop_owned(value) }
fn main() {
    owner := directxrenderer.NativeResource{}
    consume(owner)
    println(owner.id)
}
"""),
    "directxrenderer_shader_escape": ("directxrenderer", "cannot return a reference", """module main
import modules.platform.windows.directxrenderer
import sync.arc
fn shader_data(_ &directxrenderer.NativeResource, _ directxrenderer.ShaderModule, _ directxrenderer.ShaderTarget) !directxrenderer.ShaderBytes {
    return directxrenderer.ShaderBytes{bytes:[u8(1),2]}
}
fn invalid() &[]u8 {
    backend := arc.new(directxrenderer.Backend{shader_bytes:shader_data})
    owner := directxrenderer.new_shader_bytes(&backend,.quad,.vertex) or { panic(err) }
    return owner.as_bytes()
}
fn main() { println(invalid().len) }
"""),
}

POSITIVES = {
    "windowsplatform": """module main
import modules.platform.windows.windowsplatform
__global releases int
fn released(_ u64) { releases++ }
fn consume(value windowsplatform.NativeResource) { drop_owned(value) }
fn main() {
    owner := windowsplatform.new_object(windowsplatform.NativeResource{id:7,release:released},7)
    duplicate := owner.clone()
    {
        borrowed := owner.native_handle()
        assert borrowed.raw == 7
        assert owner.strong_count() == 2
    }
    drop_owned(duplicate)
    assert owner.strong_count() == 1
    drop_owned(owner)
    assert releases == 1
    consume(windowsplatform.NativeResource{id:8,release:released})
    assert releases == 2
}
""",
    "x11window": """module main
import modules.platform.linux.x11.x11window
__global releases int
fn released(_ u64) { releases++ }
fn consume(value x11window.Resource) { drop_owned(value) }
fn main() {
    owner := x11window.Resource{id:7,raw_pointer:1,release:released}
    {
        raw := x11window.borrow_raw_window(&owner,0,9,3)
        host := x11window.Host{}
        handle := raw.window_handle(&host) or { panic(err) }
        display := raw.display_handle(&host) or { panic(err) }
        assert handle.connection_resource().id == 7 && handle.window_id == 9
        assert display.connection_resource().id == 7
    }
    drop_owned(owner)
    assert releases == 1
    consume(x11window.Resource{id:8,release:released})
    assert releases == 2
}
""",
    "macosplatform": """module main
import modules.platform.macos.macosplatform
import sync.arc
__global releases int
fn released(_ u64) { releases++ }
fn consume(value macosplatform.Resource) { drop_owned(value) }
fn native(call macosplatform.NativeCall) !macosplatform.NativeReply {
    defer { drop_owned(call) }
    if call.op == .main_thread_marker { return macosplatform.NativeReply{flag:true} }
    if call.op == .keyboard_layout_id { return macosplatform.NativeReply{texts:['fixture'.to_owned()]} }
    return macosplatform.NativeReply{objects:[arc.new(macosplatform.Resource{})]}
}
fn main() {
    host := macosplatform.Host{call:native}
    platform := macosplatform.new_platform(true,macosplatform.build_classes(host),host)
    owner := macosplatform.PlatformObject{ivar:macosplatform.IvarInfo{exists:true,encoding:'^v'.to_owned(),encoding_is_pointer:true},platform:platform.downgrade()}
    {
        borrowed := macosplatform.mac_platform_ivar(&owner)
        assert borrowed.encoding == '^v' && borrowed.encoding_is_pointer
    }
    drop_owned(owner)
    drop_owned(platform)
    consume(macosplatform.Resource{id:7,release:released})
    assert releases == 1
    assert macosplatform.activation_policy_for(.headless) == .accessory
}
""",
    "directxrenderer": """module main
import modules.platform.windows.directxrenderer
import sync.arc
__global releases int
fn released(_ u64) { releases++ }
fn consume(value directxrenderer.NativeResource) { drop_owned(value) }
fn shader_data(_ &directxrenderer.NativeResource, _ directxrenderer.ShaderModule, _ directxrenderer.ShaderTarget) !directxrenderer.ShaderBytes {
    return directxrenderer.ShaderBytes{bytes:[u8(1),2]}
}
fn main() {
    mut backend := arc.new(directxrenderer.Backend{resource:directxrenderer.NativeResource{id:7,release:released},shader_bytes:shader_data})
    owner := directxrenderer.new_shader_bytes(&backend,.quad,.vertex) or { panic(err) }
    {
        borrowed := owner.as_bytes()
        assert *borrowed == [u8(1),2]
    }
    drop_owned(owner)
    backend.drop()
    assert releases == 1
    consume(directxrenderer.NativeResource{id:8,release:released})
    assert releases == 2
}
""",
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("modules", nargs="*", help="Optional subset; default is all four")
    parser.add_argument("--emit-only", action="store_true", help="Write fixture sources without invoking V")
    args = parser.parse_args()
    unknown = sorted(set(args.modules)-set(MODULES))
    duplicates = sorted(module for module in set(args.modules) if args.modules.count(module)>1)
    if unknown or duplicates:
        parser.error(f"Unknown modules: {unknown}; duplicate modules: {duplicates}")
    selected = [module for module in MODULES if not args.modules or module in args.modules]
    full_batch = set(selected) == set(MODULES)
    tag = "__".join(selected)
    fixtures = OUT / "fixtures"
    fixtures.mkdir(parents=True, exist_ok=True)
    negative_paths = {}
    positive_paths = {}
    for name, (module, expected, source) in CASES.items():
        if module not in selected:
            continue
        path = fixtures / f"{name}.v"
        path.write_text(source)
        negative_paths[name] = path
    for module in selected:
        path = fixtures / f"{module}_positive.v"
        path.write_text(POSITIVES[module])
        positive_paths[module] = path
    if args.emit_only:
        print(json.dumps({"selection": selected, "negative_fixtures": {key:str(path.relative_to(ROOT)) for key,path in negative_paths.items()},
                          "positive_fixtures": {key:str(path.relative_to(ROOT)) for key,path in positive_paths.items()},
                          "compiler_invoked": False}, indent=2))
        return
    compiler_name = os.environ.get("V_COMPILER", "v")
    compiler = Path(shutil.which(compiler_name) or compiler_name).resolve()
    if not compiler.is_file():
        raise SystemExit(f"Compiler not found: {compiler}")
    source = Path(os.environ.get("V_SOURCE_ROOT", str(compiler.parent))).resolve()
    revision = subprocess.check_output(["git", "-C", str(source), "rev-parse", "HEAD"], text=True).strip()
    modified = bool(subprocess.check_output(["git", "-C", str(source), "diff", "HEAD", "--name-only"], text=True).strip())
    if modified:
        raise SystemExit("The compiler source has tracked modifications")
    version = subprocess.check_output([str(compiler), "-version"], text=True).strip()
    reported_hash = re.search(r"\b([0-9a-f]{7,40})\s*$", version)
    if reported_hash and not revision.startswith(reported_hash.group(1)):
        raise SystemExit("Compiler version does not match V_SOURCE_ROOT")
    environment = os.environ.copy()
    temporary = Path(environment.get("TMPDIR", str(OUT / "tmp"))).resolve()
    if not temporary.is_dir() or not os.access(temporary, os.W_OK):
        temporary = OUT / "tmp"
        temporary.mkdir(parents=True, exist_ok=True)
    environment["TMPDIR"] = str(temporary)
    flags = ["-ownership", "-nocache", "-W", "-gc", "none", "-enable-globals", "-cc", "gcc", "-no-parallel", "-path", f"{ROOT}|@vlib|@vmodules"]
    report = {"selection": selected,
              "compiler": {"version": version, "revision": revision, "source_modified": modified, "ownership_enabled": True},
              "cases": [], "positive_controls": [], "steps": [], "passed": False}
    report_path = OUT / ("results.json" if full_batch else f"focused_results_{tag}.json")

    def save():
        report_path.write_text(json.dumps(report, indent=2)+"\n")

    def run(label, command, timeout=180):
        start = time.monotonic()
        log = OUT / f"{label}.log"
        try:
            result = subprocess.run(command,cwd=ROOT,env=environment,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=timeout)
            code, output, timed_out = result.returncode,result.stdout,False
        except subprocess.TimeoutExpired as error:
            output = error.stdout or ""
            if isinstance(output,bytes):
                output = output.decode(errors="replace")
            code,timed_out = 124,True
        log.write_text(output)
        report["steps"].append({"label":label,"command":command,"environment":{"TMPDIR":str(temporary)},"exit_code":code,
                                "timed_out":timed_out,"duration_seconds":round(time.monotonic()-start,3),"log":str(log.relative_to(ROOT))})
        save()
        return code,output,timed_out

    save()
    for name,path in negative_paths.items():
        module,expected,_ = CASES[name]
        code,output,timed_out = run(name,[str(compiler),*flags,"-check",str(path)])
        diagnostics = [line for line in output.splitlines() if "error:" in line]
        rejected = bool(code and not timed_out and diagnostics and all(path.name in line and expected in line for line in diagnostics))
        report["cases"].append({"case":name,"module":module,"expected":expected,"rejected":rejected,
                                 "source":str(path.relative_to(ROOT)),"sha256":hashlib.sha256(path.read_bytes()).hexdigest(),"diagnostics":diagnostics})
        save()
        if not rejected:
            raise RuntimeError(f"{name}: expected only {expected!r} in this fixture; exit {code}\n{output}")
    for module,path in positive_paths.items():
        binary = OUT / f"{module}_positive"
        code,output,timed_out = run(f"{module}_positive_build",[str(compiler),*flags,"-o",str(binary),str(path)])
        if code or timed_out:
            raise RuntimeError(f"{module} positive control failed to compile\n{output}")
        code,output,timed_out = run(f"{module}_positive_run",[str(binary)],timeout=60)
        passed = code == 0 and not timed_out and not output.strip()
        report["positive_controls"].append({"module":module,"passed":passed,"source":str(path.relative_to(ROOT)),"sha256":hashlib.sha256(path.read_bytes()).hexdigest()})
        save()
        if not passed:
            raise RuntimeError(f"{module} positive control failed\n{output}")
    report["positive_native_control"] = True
    report["rejected_cases"] = len(report["cases"])
    report["passed"] = True
    save()
    print(json.dumps(report,indent=2))


if __name__ == "__main__":
    main()
