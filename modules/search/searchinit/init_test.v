module searchinit

import modules.search.buffersearch
import modules.search.projectsearch
import modules.search.searchtextfinder

struct TestMenu {
mut:
	ready bool
}

fn (mut menu TestMenu) init_menu() {
	menu.ready = true
}

fn test_init_registers_search_services() {
	mut menu := TestMenu{}
	mut registry := buffersearch.Registry{}
	mut projects := projectsearch.SearchContext{}
	finder := searchtextfinder.Host{observe_new: fn () ! {}}
	init(mut menu, mut registry, mut projects, &finder)!
	assert menu.ready && registry.observe_new_workspaces && projects.initialized
}
