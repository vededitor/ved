// SPDX-License-Identifier: GPL-3.0-or-later
module conversation

pub struct ProfileModel implements IClone {
pub mut:
	name           string
	supports_tools bool
}

// Native agent::Thread profile/model/trust snapshots are populated by the host.
// Persistence and native model selection are dispatched through HostEffect.
@[heap]
pub struct NativeProfileThread {
pub mut:
	session_id       string
	profile          string
	model            ?ProfileModel
	thread_only      bool
	restricted       bool
	downgraded       bool
	default_profile  string
	profile_defaults map[string]ProfileModel
}

// conversation_view.rs:261
pub fn (native &NativeProfileThread) profile_id(_ &ViewContext) string {
	return native.profile.clone()
}

// conversation_view.rs:265
pub fn (mut native NativeProfileThread) set_profile(profile_id string, mut cx ViewContext) {
	// Apply the profile and let the thread swap to its default model.
	native.profile = profile_id.clone()
	if model := native.profile_defaults[profile_id] { native.model = model.clone() }
	cx.effect(HostEffect{
		kind:       'native_set_profile'
		session_id: native.session_id.clone()
		payload:    {
			'profile_id': profile_id.clone()
		}
	})
}

// conversation_view.rs:272
pub fn (native &NativeProfileThread) profiles_supported(_ &ViewContext) bool {
	if model := native.model { return model.supports_tools }
	return false
}

// conversation_view.rs:278
pub fn (native &NativeProfileThread) model_selected(_ &ViewContext) bool {
	return native.model != none
}

// conversation_view.rs:282
pub fn (mut native NativeProfileThread) pick_profile(profile_id string, thread_only bool, mut cx ViewContext) {
	if thread_only {
		native.thread_only = true
		cx.effect(HostEffect{ kind: 'native_mark_thread_only', session_id: native.session_id.clone() })
	}
	native.set_profile(profile_id.clone(), mut cx)
	native.default_profile = native.profile.clone()
	cx.effect(HostEffect{
		kind:       'native_save_default_profile'
		session_id: native.session_id.clone()
		payload:    {
			'profile_id': native.profile.clone()
		}
	})
}

// conversation_view.rs:292
pub fn (native &NativeProfileThread) is_restricted(_ &ViewContext) bool {
	return native.restricted
}

// conversation_view.rs:299
pub fn (native &NativeProfileThread) profile_downgraded(_ &ViewContext) bool {
	return native.downgraded
}
