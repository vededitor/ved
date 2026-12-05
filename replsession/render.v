// SPDX-License-Identifier: GPL-3.0-or-later
module replsession

pub fn (session &Session) render() SessionElement {
	mut status := ?string(none)
	mut interrupt := []SessionButton{}
	match session.kernel_state.kind {
		.running {
			if info := session.api.kernel_info(&session.kernel_state.running[0]) {
				status = info.language_name.clone()
			}
			interrupt << SessionButton{ id: 'interrupt', label: 'Interrupt', subtle: true, kind: .interrupt, session: session.identity.clone(), api: session.api.clone() }
		}
		.starting { status = 'Starting' }
		.errored { status = 'Error: ${session.kernel_state.error}' }
		.shutting_down { status = 'Shutting Down' }
		.shutdown { status = 'Shutdown' }
		.restarting { status = 'Restarting' }
	}
	mut color := StatusColor.modified
	match session.kernel_state.kind {
		.running {
			state := session.api.kernel_execution_state(&session.kernel_state.running[0])
			color = match state {
				.idle { .success }
				.terminating, .dead { .disabled }
				.busy, .unknown, .starting, .restarting, .auto_restarting, .other { .modified }
			}
		}
		.errored { color = .error }
		.shutdown { color = .disabled }
		.starting, .shutting_down, .restarting { color = .modified }
	}
	status_text := if text := status { ?string('(${text})') } else { ?string(none) }
	return SessionElement{
		specification: session.kernel_specification.clone()
		status_color:  color
		name:          session.kernel_specification.name.clone()
		status_text:   status_text
		shutdown:      SessionButton{
			id:       'shutdown'
			label:    'Shutdown'
			subtle:   true
			disabled: session.kernel_state.kind in [
				.shutting_down,
				.restarting,
			]
			kind:     .shutdown
			session:  session.identity.clone()
			api:      session.api.clone()
		}
		interrupt:     interrupt
	}
}
