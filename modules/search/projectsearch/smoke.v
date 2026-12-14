// SPDX-License-Identifier: GPL-3.0-or-later
module projectsearch

pub fn self_test() ! {
	if split_glob_patterns('src/{a,b},test\\,data,,') != ['src/{a,b}', 'test\\,data', '', ''] {
		return error('Project search glob splitting failed')
	}
	if !contains_uppercase('ⅣⒶ𝔘') || contains_uppercase('abcǅ') {
		return error('Project search Unicode smartcase failed')
	}
	if trim_unicode_whitespace('\u00a0\u2003src/**\u2003\u00a0') != 'src/**' {
		return error('Project search Unicode glob trimming failed')
	}
	mut cx := SearchContext{}
	init(mut cx)
	project := cx.add_project(ProjectState{})
	workspace := cx.add_workspace(project)!
	model := new_project_search(project, workspace, mut cx)!
	view := new_project_search_view(workspace, model, none, mut cx)!
	if view.render(cx).children.len == 0 { return error('Project search landing view is empty') }
	view.set_query('needle', mut cx)
	view.search(.manual, mut cx)
	state := cx.model(model.id) or { return error('Project search state is missing') }
	if state.pending_search != none {
		return error('Missing native query adapter was treated as successful')
	}
	cx.release(view.id)
	cx.release(model.id)
	cx.release(workspace)
	cx.release(project)
}
