// SPDX-License-Identifier: GPL-3.0-or-later
module x11window

// The XcbAtoms macro expands into this complete typed atom inventory.
pub enum AtomName {
	xa_atom
	xdndaware
	xdndstatus
	xdndenter
	xdndleave
	xdndposition
	xdndselection
	xdnddrop
	xdndfinished
	xdndtypelist
	xdndactioncopy
	text_uri_list
	utf8_string
	text
	string
	text_plain_utf8
	text_plain
	xdnd_data
	wm_protocols
	wm_delete_window
	wm_change_state
	wm_transient_for
	net_wm_pid
	net_wm_name
	net_wm_icon
	net_wm_state
	net_wm_state_maximized_vert
	net_wm_state_maximized_horz
	net_wm_state_fullscreen
	net_wm_state_hidden
	net_wm_state_focused
	net_active_window
	net_wm_sync_request
	net_wm_sync_request_counter
	net_wm_bypass_compositor
	net_wm_moveresize
	net_wm_window_type
	net_wm_window_type_notification
	net_wm_window_type_dialog
	net_wm_state_modal
	net_wm_sync
	net_supported
	motif_wm_hints
	gtk_show_window_menu
	gtk_frame_extents
	gtk_edge_constraints
	net_client_list_stacking
	wm_name
	wm_class
	cardinal
	window
	atom
}

pub const atom_count = 52

pub struct Atoms implements Copy {
pub:
	values [52]u32
}

pub fn (atoms &Atoms) get(name AtomName) u32 { return atoms.values[int(name)] }

pub fn (name AtomName) wire_name() string {
	return match name {
		.xa_atom { 'XA_ATOM' }
		.xdndaware { 'XdndAware' }
		.xdndstatus { 'XdndStatus' }
		.xdndenter { 'XdndEnter' }
		.xdndleave { 'XdndLeave' }
		.xdndposition { 'XdndPosition' }
		.xdndselection { 'XdndSelection' }
		.xdnddrop { 'XdndDrop' }
		.xdndfinished { 'XdndFinished' }
		.xdndtypelist { 'XdndTypeList' }
		.xdndactioncopy { 'XdndActionCopy' }
		.text_uri_list { 'text/uri-list' }
		.utf8_string { 'UTF8_STRING' }
		.text { 'TEXT' }
		.string { 'STRING' }
		.text_plain_utf8 { 'text/plain;charset=utf-8' }
		.text_plain { 'text/plain' }
		.xdnd_data { 'XDND_DATA' }
		.wm_protocols { 'WM_PROTOCOLS' }
		.wm_delete_window { 'WM_DELETE_WINDOW' }
		.wm_change_state { 'WM_CHANGE_STATE' }
		.wm_transient_for { 'WM_TRANSIENT_FOR' }
		.net_wm_pid { '_NET_WM_PID' }
		.net_wm_name { '_NET_WM_NAME' }
		.net_wm_icon { '_NET_WM_ICON' }
		.net_wm_state { '_NET_WM_STATE' }
		.net_wm_state_maximized_vert { '_NET_WM_STATE_MAXIMIZED_VERT' }
		.net_wm_state_maximized_horz { '_NET_WM_STATE_MAXIMIZED_HORZ' }
		.net_wm_state_fullscreen { '_NET_WM_STATE_FULLSCREEN' }
		.net_wm_state_hidden { '_NET_WM_STATE_HIDDEN' }
		.net_wm_state_focused { '_NET_WM_STATE_FOCUSED' }
		.net_active_window { '_NET_ACTIVE_WINDOW' }
		.net_wm_sync_request { '_NET_WM_SYNC_REQUEST' }
		.net_wm_sync_request_counter { '_NET_WM_SYNC_REQUEST_COUNTER' }
		.net_wm_bypass_compositor { '_NET_WM_BYPASS_COMPOSITOR' }
		.net_wm_moveresize { '_NET_WM_MOVERESIZE' }
		.net_wm_window_type { '_NET_WM_WINDOW_TYPE' }
		.net_wm_window_type_notification { '_NET_WM_WINDOW_TYPE_NOTIFICATION' }
		.net_wm_window_type_dialog { '_NET_WM_WINDOW_TYPE_DIALOG' }
		.net_wm_state_modal { '_NET_WM_STATE_MODAL' }
		.net_wm_sync { '_NET_WM_SYNC' }
		.net_supported { '_NET_SUPPORTED' }
		.motif_wm_hints { '_MOTIF_WM_HINTS' }
		.gtk_show_window_menu { '_GTK_SHOW_WINDOW_MENU' }
		.gtk_frame_extents { '_GTK_FRAME_EXTENTS' }
		.gtk_edge_constraints { '_GTK_EDGE_CONSTRAINTS' }
		.net_client_list_stacking { '_NET_CLIENT_LIST_STACKING' }
		.wm_name { 'WM_NAME' }
		.wm_class { 'WM_CLASS' }
		.cardinal { 'CARDINAL' }
		.window { 'WINDOW' }
		.atom { 'ATOM' }
	}
}
