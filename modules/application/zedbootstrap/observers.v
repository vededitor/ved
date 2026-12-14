// SPDX-License-Identifier: GPL-3.0-or-later
module zedbootstrap

pub fn node_settings_changed(mut r Runner, settings &Settings) ! {
	mut node := Text{}
	mut npm := Text{}
	if settings.node_path.present {
		expanded := r.checked(Call{ op: .expand_tilde, text: settings.node_path.value.clone() })!
		node = Text{ present: true, value: expanded.text.clone() }
		if settings.npm_path.present {
			value := r.checked(Call{ op: .expand_tilde, text: settings.npm_path.value.clone() })!
			npm = Text{ present: true, value: value.text.clone() }
		} else {
			parent := r.checked(Call{ op: .path_parent, text: node.value.clone() })!
			joined := r.checked(Call{
				op:    .path_join
				text:  if parent.present {
					parent.text.clone()
				} else {
					''.to_owned()
				}
				other: 'npm'.to_owned()
			})!
			npm = Text{ present: true, value: joined.text.clone() }
		}
	}
	r.log_and_discard(Call{ op: .node_options, node: NodeOptions{ allow_path_lookup: !settings.node_ignore_system_version, allow_binary_download: true, node: node, npm: npm } }, '')!
}

pub fn settings_changed(mut r Runner, settings &Settings) ! {
	windows := r.checked(Call{ op: .all_windows })!
	for window in windows.windows {
		r.ignore(Call{ op: .set_window_background, window: window.clone(), text: settings.background_appearance.clone() })!
	}
	r.perform(Call{ op: .set_text_mode, number: u64(settings.rendering) })!
	if settings.current_server_url != settings.server_url {
		r.perform(Call{ op: .set_server_url, text: settings.server_url.clone() })!
		if settings.client_connected { r.checked(Call{ op: .reconnect })! }
	}
}
