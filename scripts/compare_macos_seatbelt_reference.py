#!/usr/bin/env python3
"""Compare the V policy generator byte-for-byte with the unchanged pinned Rust functions."""
from pathlib import Path
import hashlib
import json
import os
import subprocess
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build/ranks_151_155/seatbelt_reference"
REVISION = "1ee5d079e0c70319134f3579db345be210b808bb"
SOURCE = "crates/sandbox/src/macos_seatbelt.rs"
SOURCE_BLOB = "51792c39d97bc088333836b3a12e3bfc4400d1c1"
URL = f"https://raw.githubusercontent.com/zed-industries/zed/{REVISION}/{SOURCE}"

def text_literal(value):
    return json.dumps(value, ensure_ascii=False)

def v_literal(value):
    return "'" + value.replace("\\", "\\\\").replace("'", "\\'").replace("$", "\\$").replace("\n", "\\n").replace("\r", "\\r").replace("\t", "\\t") + "'"

CASES = [
    {},
    {"writable": ["/project", "/scratch"]},
    {"write_all": True},
    {"protected": ["/project/.git/config", "/project/.git/HEAD"], "writable": ["/project"]},
    {"disallow": ["/project/private"], "allow": ["/project/private/public"], "writable": ["/project"]},
    {"disallow": ["/project"], "allow": ["/"], "writable": ["/project/src"]},
    {"disallow": ["/project"], "allow": ["/outside"], "writable": ["/project"]},
    {"disallow": ["/project"], "allow": ["/projectile"], "writable": ["/project"]},
    {"disallow": ["/hidden/a"], "allow": ["/hidden/a/b", "/else"], "write_all": True},
    {"network": "all", "ports": [22], "services": False},
    {"network": "proxy", "port": 18080},
    {"network": "proxy", "port": 18080, "ports": [22, 443, 9418]},
    {"network": "proxy", "port": 18080, "services": True},
    {"network": "none", "services": True, "ports": [22]},
    {"sockets": ["/private/tmp/agent.sock", '/private/tmp/a"b\\c']},
    {"names": [".envrc", "E.n[v]+(x)?$^|{}\\é"], "protected": ["/project/a/b", "/project/a-/c"]},
    {"writable": ["/project//./src/", "/project"], "allow": ["/project/src", "/project/src"], "disallow": ["/project"]},
    {"protected": ["foo/bar/baz", "./foo/bar", "/absolute//./path/leaf", "single"]},
    {"protected": ["./a/b", "../b/c", "!normal/sub/leaf", "/absolute/../b/leaf"]},
    {"writable": ["/tmp/a\nb", '/tmp/"quoted"\\name'], "protected": ["/tmp/a\nb/private"]},
]

def rust_vec(values, owned=False):
    suffix = ".to_owned()" if owned else ""
    return "vec![" + ", ".join(text_literal(v) + suffix for v in values) + "]"

def rust_case(case, index):
    arrays = {name: rust_vec(case.get(key, []), True) for name, key in [
        ("writable", "writable"), ("protected", "protected"), ("disallow", "disallow"),
        ("allow", "allow"), ("sockets", "sockets"), ("names", "names")]}
    network = {"none": "NetworkAccess::None", "all": "NetworkAccess::All",
               "proxy": f"NetworkAccess::LocalhostPort({case.get('port', 1)})"}[case.get("network", "none")]
    declarations = "\n".join(f"let {name}: Vec<String> = {value};" for name, value in arrays.items())
    ports = "vec![" + ", ".join(str(n) for n in case.get("ports", [])) + "]"
    return f"""
    {{
        {declarations}
        let as_paths = |values: &Vec<String>| values.iter().map(|s| PathBuf::from(s)).collect::<Vec<_>>();
        let writable_paths = as_paths(&writable);
        let protected_paths = as_paths(&protected);
        let disallow_paths = as_paths(&disallow);
        let allow_paths = as_paths(&allow);
        let socket_paths = as_paths(&sockets);
        let permissions = SandboxPermissions {{
            network: {network},
            allow_system_network_services: {str(case.get("services", False)).lower()},
            allow_fs_write: {str(case.get("write_all", False)).lower()},
        }};
        let names = names.into_iter().map(ProtectedFileName).collect::<Vec<_>>();
        let ports: Vec<u16> = {ports};
        let profile = generate_seatbelt_config(
            &writable_paths.iter().map(PathBuf::as_path).collect::<Vec<_>>(),
            &protected_paths.iter().map(PathBuf::as_path).collect::<Vec<_>>(),
            &names,
            &disallow_paths.iter().map(PathBuf::as_path).collect::<Vec<_>>(),
            &allow_paths.iter().map(PathBuf::as_path).collect::<Vec<_>>(),
            &socket_paths.iter().map(PathBuf::as_path).collect::<Vec<_>>(),
            &ports, permissions).unwrap();
        std::fs::write({text_literal(str(BUILD / 'rust' / f'{index}.sb'))}, profile).unwrap();
    }}
    """

def v_case(case, index):
    arrays = []
    for field, key in [("writable_directories", "writable"), ("protected_paths", "protected"),
                       ("paths_disallowing_reads", "disallow"), ("paths_allowing_reads", "allow"),
                       ("allowed_unix_socket_paths", "sockets")]:
        if case.get(key):
            arrays.append(field + ": [" + ", ".join(v_literal(v) for v in case[key]) + "]")
    if case.get("names"):
        arrays.append("protected_file_names: [" + ", ".join(
            "macosseatbelt.new_protected_file_name(" + v_literal(v) + ") or { panic(err) }"
            for v in case["names"]) + "]")
    if case.get("ports"):
        arrays.append("allowed_tcp_ports: [u16(" + str(case["ports"][0]) + ")" +
                      "".join(", " + str(n) for n in case["ports"][1:]) + "]")
    mode = {"none": "none", "all": "all", "proxy": "localhost_port"}[case.get("network", "none")]
    fields = "\n".join(arrays)
    return f"""
    request_{index} := macosseatbelt.ConfigRequest {{
        {fields}
        permissions: macosseatbelt.SandboxPermissions {{
            network: macosseatbelt.NetworkAccess {{ mode: .{mode}, port: {case.get("port", 0)} }}
            allow_system_network_services: {str(case.get("services", False)).lower()}
            allow_fs_write: {str(case.get("write_all", False)).lower()}
        }}
    }}
    profile_{index} := macosseatbelt.generate_seatbelt_config(&request_{index}) or {{ panic(err) }}
    os.write_file({v_literal(str(BUILD / 'v' / f'{index}.sb'))}, profile_{index}) or {{ panic(err) }}
    """

def main():
    BUILD.mkdir(parents=True, exist_ok=True)
    (BUILD / "rust").mkdir(exist_ok=True)
    (BUILD / "v").mkdir(exist_ok=True)
    raw = urllib.request.urlopen(URL, timeout=60).read()
    blob = hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()
    assert blob == SOURCE_BLOB, (blob, SOURCE_BLOB)
    source = raw.decode().splitlines(keepends=True)
    (BUILD / "macos_seatbelt.rs").write_bytes(raw)
    rust_prelude = """
use std::collections::BTreeSet;
use std::path::{Path, PathBuf};
type Result<T> = std::result::Result<T, String>;
trait OptionContext<T> { fn with_context<F: FnOnce() -> String>(self, f: F) -> Result<T>; }
impl<T> OptionContext<T> for Option<T> {
    fn with_context<F: FnOnce() -> String>(self, f: F) -> Result<T> { self.ok_or_else(f) }
}
struct ProtectedFileName(String);
impl ProtectedFileName { fn as_str(&self) -> &str { &self.0 } }
"""
    # The generator and helpers are copied without changing a token.
    rust_source = rust_prelude + "".join(source[32:75]) + "".join(source[255:700])
    rust_source += "\nfn main() {\n" + "".join(rust_case(c, i) for i, c in enumerate(CASES)) + "\n}\n"
    rust_path = BUILD / "reference.rs"
    rust_path.write_text(rust_source)
    subprocess.run(["rustc", "--version"], check=True)
    subprocess.run(["rustc", "--edition=2021", str(rust_path), "-o", str(BUILD / "reference")], check=True)
    subprocess.run([str(BUILD / "reference")], check=True)

    v_source = "module main\nimport modules.sandbox.macosseatbelt\nimport os\nfn main() {\n"
    v_source += "".join(v_case(c, i) for i, c in enumerate(CASES)) + "\n}\n"
    v_path = BUILD / "policy_reference.v"
    v_path.write_text(v_source)
    compiler = os.environ.get("V_COMPILER", "v")
    command = [compiler, "-ownership", "-W", "-gc", "none", "-cc", "gcc",
               "-nocache", "-no-parallel", "-path", f"{ROOT}|@vlib|@vmodules",
               "-o", str(BUILD / "policy_reference"), str(v_path)]
    subprocess.run(command, cwd=ROOT, check=True)
    subprocess.run([str(BUILD / "policy_reference")], check=True)
    for i, case in enumerate(CASES):
        rust = (BUILD / "rust" / f"{i}.sb").read_bytes()
        v = (BUILD / "v" / f"{i}.sb").read_bytes()
        if rust != v:
            import difflib
            print("Case", i, case)
            print("".join(difflib.unified_diff(rust.decode().splitlines(True), v.decode().splitlines(True), fromfile="Rust", tofile="V")))
            raise SystemExit("Seatbelt policy differs from pinned Rust source")
    print(json.dumps({"seatbelt_reference_cases": len(CASES), "source_revision": REVISION,
                      "source_blob_sha": blob, "result": "all byte-for-byte comparisons passed"}))

if __name__ == "__main__":
    main()
