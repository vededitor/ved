module main

import modules.project.agentregistrystore as registry
import modules.collaboration.livekitclient as livekit
import modules.settings.sandboxsettings

fn trace(message &string) {
	println(*message)
}

fn main() {
	agent := registry.RegistryAgent(registry.RegistryNpxAgent{
		metadata_value: registry.RegistryAgentMetadata{
			id: 'example-agent'.to_owned()
			name: 'Example Agent'.to_owned()
		}
		package: 'example-agent'.to_owned()
	})
	assert *agent.name() == 'Example Agent'
	assert agent.supports_current_platform()

	mut settings := sandboxsettings.Context{}
	row := sandboxsettings.render_host_row(0, 'example.com'.to_owned(), &settings)
	section := sandboxsettings.render_list_section('Domains', '', [row],
		sandboxsettings.render_add_host_input(&settings), sandboxsettings.Hsla{})
	assert section.children.len == 3
	sandboxsettings.set_sandbox_enabled(true, mut settings)
	update := settings.pending.pop_left()
	mut user := sandboxsettings.UserSettings{}
	update.apply(mut user)
	assert (user.sandbox.allow_unsandboxed or { true }) == false

	event := livekit.room_event_from_livekit(livekit.NativeEvent(livekit.NativeRoomMetadataChanged{
		old_metadata: 'before'.to_owned()
		metadata: 'after'.to_owned()
	}), trace) or { panic('metadata event was dropped') }
	match event {
		livekit.RoomMetadataChanged {
			assert event.old_metadata == 'before' && event.metadata == 'after'
		}
		else { panic('unexpected converted event') }
	}
	println('Three ports: borrowed registry metadata, consumed settings update, and moved LiveKit event passed.')
}
