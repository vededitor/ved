// SPDX-License-Identifier: Apache-2.0
module gpuiplatform

import os
import encoding.utf8

pub enum EnvironmentTarget {
	unix
	windows
	other
}

pub struct GraphicalEnvironment implements IClone {
pub:
	target           EnvironmentTarget
	wayland_display  ?string
	x11_display      ?string
	xdg_runtime_dir  ?string
	current_desktop  ?string
	activation_token ?string
	session_id       ?u32
}

pub struct WindowingRequest implements IClone {
pub:
	windowed    bool
	environment GraphicalEnvironment
}

pub struct CommandEnvironment {
pub mut:
	variables map[string]string
	removed   []string
}

pub struct CompositorFeatures {
pub:
	wayland bool
	x11     bool
}

// Windows supplies this single OS query. Its failure maps to an absent session,
// exactly as ProcessIdToSessionId(...).is_ok().then_some(session_id).
pub fn detect_windows_environment(query fn () !u32) GraphicalEnvironment {
	session := query() or { return GraphicalEnvironment{ target: .windows } }
	return GraphicalEnvironment{ target: .windows, session_id: session }
}

pub fn detect_other_environment() GraphicalEnvironment {
	return GraphicalEnvironment{ target: .other }
}

pub fn detect_graphical_environment() GraphicalEnvironment {
	$if linux || freebsd {
		return detect_unix_environment()
	} $else $if windows {
		return detect_windows_environment(native_windows_session_id)
	} $else {
		return detect_other_environment()
	}
}

fn detect_unix_environment() GraphicalEnvironment {
	return GraphicalEnvironment{ target: .unix, wayland_display: os.getenv_opt('WAYLAND_DISPLAY'), x11_display: os.getenv_opt('DISPLAY'), xdg_runtime_dir: os.getenv_opt('XDG_RUNTIME_DIR'), current_desktop: os.getenv_opt('XDG_CURRENT_DESKTOP') }
}

pub fn apply_graphical_environment(environment &GraphicalEnvironment, mut command CommandEnvironment) {
	if environment.target != .unix { return }
	apply_environment_value('WAYLAND_DISPLAY', environment.wayland_display, mut command)
	apply_environment_value('DISPLAY', environment.x11_display, mut command)
	apply_environment_value('XDG_RUNTIME_DIR', environment.xdg_runtime_dir, mut command)
}

fn apply_environment_value(name string, value ?string, mut command CommandEnvironment) {
	if text := value {
		command.variables[name] = text.clone()
	} else {
		command.variables.delete(name)
		command.removed << name.clone()
	}
}

pub fn (environment &GraphicalEnvironment) desktop_environment() ?string {
	if environment.target != .unix { return none }
	if text := environment.current_desktop {
		if text.len > 0 && utf8.validate_str(text) { return text.clone() }
	}
	return none
}

pub fn environment_compositor(environment &GraphicalEnvironment, features CompositorFeatures) string {
	if features.wayland {
		if value := environment.wayland_display {
			if value.len > 0 { return 'Wayland' }
		}
	}
	if features.x11 {
		if value := environment.x11_display {
			if value.len > 0 { return 'X11' }
		}
	}
	return 'headless'
}

pub fn guess_compositor() string {
	if _ := os.getenv_opt('ZED_HEADLESS') { return 'headless' }
	mut features := CompositorFeatures{}
	$if wayland ? {
		features = CompositorFeatures{ ...features, wayland: true }
	}
	$if x11 ? {
		features = CompositorFeatures{ ...features, x11: true }
	}
	environment := detect_graphical_environment()
	return environment_compositor(&environment, features)
}
