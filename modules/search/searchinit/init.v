// SPDX-License-Identifier: GPL-3.0-or-later
module searchinit

import modules.search.buffersearch
import modules.search.projectsearch
import modules.search.searchtextfinder

pub interface Menu {
mut:
	init_menu()
}

pub fn init(mut host Menu, mut buffers buffersearch.Registry, mut projects projectsearch.SearchContext,
	finder &searchtextfinder.Host) ! {
	host.init_menu()
	buffersearch.init(mut buffers)
	projectsearch.init(mut projects)
	searchtextfinder.init(finder)!
}
