// Zed crates/languages/src/package_json.rs.
module packagejsondata
import time
import sync.arc
pub struct PackageJson {pub: mtime time.Time data PackageJsonData}
pub struct Script {pub: path arc.Arc[string] name string}
// The lenient JSON decoder supplies owned snapshots with non-object fields
// excluded; dev_engine_managers contains names in source array traversal order.
pub struct PackageFields {
pub:
	scripts []string
	dev_dependencies []string
	dependencies []string
	package_manager ?string
	dev_engine_managers []string
}
pub struct PackageJsonData {
pub mut:
	jest_package_path ?arc.Arc[string]
	mocha_package_path ?arc.Arc[string]
	vitest_package_path ?arc.Arc[string]
	jasmine_package_path ?arc.Arc[string]
	bun_package_path ?arc.Arc[string]
	node_package_path ?arc.Arc[string]
	scripts []Script
	package_manager ?string
}
fn manager_name(value &string) ?string {
	name:=value.all_before('@')
	if name in ['pnpm','yarn','npm','bun'] {return name}
	return none
}
fn package_manager_from_package_json(fields &PackageFields) ?string {
	if manager:=fields.package_manager {if name:=manager_name(&manager) {return name}}
	for i in 0 .. fields.dev_engine_managers.len {if name:=manager_name(&fields.dev_engine_managers[i]) {return name}}
	return none
}
pub fn new(path arc.Arc[string],fields &PackageFields) PackageJsonData {
	mut d:=PackageJsonData{package_manager:package_manager_from_package_json(fields)}
	names:=fields.scripts.clone()
	for name in names {d.scripts << Script{path:path.clone(),name:name.clone()}}
	for dependency in ['jest','mocha','vitest','jasmine','@types/bun','@types/node'] {
		if dependency !in fields.dev_dependencies && dependency !in fields.dependencies {continue}
		match dependency {
			'jest' {d.jest_package_path=path.clone()}
			'mocha' {d.mocha_package_path=path.clone()}
			'vitest' {d.vitest_package_path=path.clone()}
			'jasmine' {d.jasmine_package_path=path.clone()}
			'@types/bun' {d.bun_package_path=path.clone()}
			'@types/node' {d.node_package_path=path.clone()}
			else {}
		}
	}
	d.sort_scripts()
	return d
}
fn compare_scripts(a &Script,b &Script) int {
	pa:=a.path.get()
	pb:=b.path.get()
	if *pa<*pb {return -1}
	if *pa>*pb {return 1}
	return if a.name<b.name {-1} else if a.name>b.name {1} else {0}
}
fn (mut d PackageJsonData) sort_scripts() {
	d.scripts.sort_with_compare(compare_scripts)
	mut i:=1
	for i<d.scripts.len {
		if compare_scripts(&d.scripts[i-1],&d.scripts[i])==0 {d.scripts.delete(i)} else {i++}
	}
}
pub fn (mut d PackageJsonData) merge(other PackageJsonData) {
	if d.jest_package_path==none {d.jest_package_path=other.jest_package_path}
	if d.mocha_package_path==none {d.mocha_package_path=other.mocha_package_path}
	if d.vitest_package_path==none {d.vitest_package_path=other.vitest_package_path}
	if d.jasmine_package_path==none {d.jasmine_package_path=other.jasmine_package_path}
	if d.bun_package_path==none {d.bun_package_path=other.bun_package_path}
	if d.node_package_path==none {d.node_package_path=other.node_package_path}
	d.scripts << other.scripts
	d.sort_scripts()
	if d.package_manager==none {d.package_manager=other.package_manager}
}
