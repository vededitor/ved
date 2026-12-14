module main

import modules.foundation.sumtree
import modules.project.contextserverstore
import modules.platform.windows.directwrite
import modules.debugger.debuggerrunning
import modules.project.bufferstore
import modules.platform.macos.metalrenderer
import modules.platform.windows.windowsevents
import modules.vim.vimstate
import modules.ui.picker
import modules.collaboration.callroom

fn clone_int(value &int) int { return *value }

fn equal_int(left &int, right &int) bool { return *left == *right }

fn item_summary(value &int, _ &int) int { return *value }

fn zero(_ &int) int { return 0 }

fn add(left &int, right &int, _ &int) int { return *left + *right }

fn compare(left &int, right &int) int {
	return if *left < *right {
		-1
	} else if *left > *right {
		1
	} else {
		0
	}
}

fn main() {
	cx := 0
	operations := sumtree.Operations[int, int, int, int]{
		clone_item:    clone_int
		clone_summary: clone_int
		equal_item:    equal_int
		item_summary:  item_summary
		zero_summary:  zero
		add_summary:   add
		item_key:      clone_int
		clone_key:     clone_int
		compare_key:   compare
		zero_key:      zero
		add_key:       add
	}
	mut tree := sumtree.from_iter(operations, [1, 2, 3], &cx)
	snapshot := tree.clone()
	tree.push(4, &cx)
	assert *snapshot.summary() == 6 && *tree.summary() == 10
	assert snapshot.len() == 3 && tree.len() == 4
	assert !tree.shares_root(&snapshot)
	assert contextserverstore.bounded_timeout(900, 60) == 600
	configuration := contextserverstore.Configuration{
		kind:    .http
		headers: {
			'Authorization': 'Bearer fixture'
		}
	}
	assert configuration.has_static_auth_header()
	assert directwrite.to_unorm8(0.5) == 128
	assert debuggerrunning.PaneKind.frames.label() == 'Frames'
	left := bufferstore.ProjectTransaction{}
	right := bufferstore.ProjectTransaction{}
	assert left.equals(&right)
	assert metalrenderer.aligned_instance_offset(257) == 512
	assert windowsevents.logical_point(8, 6, 2) == windowsevents.Point{ x: 4, y: 3 }
	assert vimstate.Mode.helix_normal.has_selection()
	assert vimstate.Mode.helix_select.display() == 'SELECT'
	assert (picker.rems(7).as_rems() or { panic('rem size') }) == 7
	assert picker.default_shape_for_layout(picker.Centered{ width: picker.rems(34), height: picker.rems(24) }, .right).width == picker.viewport(0.6)
	identity := '+42'
	assert (callroom.participant_user_id(&identity) or { panic(err) }) == u64(42)
	assert callroom.RoomStatus.online.is_online()
	assert callroom.RoomStatus.offline.is_offline()
	println('top200 after150 batch3: combined ownership checks passed')
}
