// SPDX-License-Identifier: GPL-3.0-or-later
module extensioncompilationbench

import sync.arc
import os
import time
import modules.extensions.extensionbuilder
import modules.extensions.extensionmanifest as manifest

pub const seed = u64(9999)
pub const group_name = 'load'
pub const benchmark_id = 1

// Capability for the source test extension. It authorizes only its
// fixture command, not arbitrary process execution.
struct EchoCapability {}
fn (_ &EchoCapability) allows(command &string,args &[]string) bool {
 return *command == 'echo' && args.len == 1 && args[0] == 'hello!'
}
pub fn test_manifest() manifest.ExtensionManifest {
 return manifest.ExtensionManifest{
  id:manifest.shared_text('test-extension')
  name:'Test Extension'
  version:manifest.shared_text('0.1.0')
  schema_version:manifest.SchemaVersion{value:1}
  description:'An extension for use in tests.'
  lib:manifest.LibManifestEntry{kind:.rust,version:'0.1.0'}
  language_servers:{'gleam':manifest.LanguageServerManifestEntry{}}
  capabilities:[manifest.ExtensionCapability(manifest.ProcessExec{matcher:EchoCapability{}})]
 }
}

// Missing application and WasmHost integrations. The native benchmark host
// owns all runtime resources and destroys loaded extensions after each sample.
pub interface WasmHost {
 load_extension([]u8,&arc.Arc[manifest.ExtensionManifest]) !
}
pub interface BenchmarkHost {
 init_test_context(u64,bool,string) !
 init_async_runtime() !
 new_builder(string,string) !extensionbuilder.ExtensionBuilder
 temp_tree([]string) !string
 remove_temp_tree(string)
 new_wasm_host(string,int,string,bool) !WasmHost
}

pub fn init(host &BenchmarkHost) ! {
 // Deterministic dispatcher with parking permitted, test settings store,
 // and release-channel version 0.0.0.
 host.init_test_context(seed,true,'0.0.0')!
 host.init_async_runtime()!
}

pub fn user_agent(version string,operating_system string,arch string) string {
 return 'Zed Extension CLI/${version} (${operating_system}; ${arch})'
}
pub fn wasm_bytes(builder &extensionbuilder.ExtensionBuilder,path &string,mut fixture manifest.ExtensionManifest) ![]u8 {
 mut build_manifest := extensionbuilder.Manifest{id:'test-extension',library_kind:.rust,version:'0.1.0'}
 builder.compile_extension(path,mut build_manifest,extensionbuilder.CompileExtensionOptions{
  release:true
  max_concurrency:extensionbuilder.CompilationConcurrency{unbounded:true}
 })!
 fixture.lib.version = build_manifest.version.clone()
 return os.read_bytes(os.join_path(*path,'extension.wasm'))
}

pub struct BenchmarkResult {
pub:
 elapsed_ns []i64
}
pub fn extension_benchmarks(host &BenchmarkHost,crate_dir string,version string,operating_system string,arch string,samples int) !BenchmarkResult {
 init(host)!
 // Local cache directory avoids downloading the SDK on every run.
 build_dir := os.join_path(crate_dir,'benches','.build')
 builder := host.new_builder(user_agent(version,operating_system,arch),build_dir)!
 path := os.join_path(os.dir(os.dir(crate_dir)),'extensions','test-extension')
 mut fixture := test_manifest()
 bytes := wasm_bytes(&builder,&path,mut fixture)!
 shared_manifest := arc.new(fixture)
 extensions_dir := host.temp_tree(['installed','work'])!
 defer { host.remove_temp_tree(extensions_dir.clone()) }
 work_dir := os.join_path(os.real_path(extensions_dir),'work')
 // Fake HTTP always responds with status 404 and "not found"; the Node
 // runtime is unavailable, with a fresh extension-host proxy.
 wasm_host := host.new_wasm_host(work_dir,404,'not found',false)!
 mut elapsed := []i64{}
 for _ in 0 .. samples {
  // Criterion iter_batched SmallInput: duplicate Wasm bytes outside timing.
  owned_bytes := bytes.clone()
  mut clock := time.new_stopwatch()
  wasm_host.load_extension(owned_bytes,&shared_manifest)!
  elapsed << clock.elapsed().nanoseconds()
 }
 return BenchmarkResult{elapsed_ns:elapsed}
}
