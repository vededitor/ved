module extensioncard

import sync.arc

pub enum StatusKind {
	not_installed
	installing
	upgrading
	removing
	installed
}

pub struct ExtensionStatus implements IClone {
pub:
	kind    StatusKind
	version string
}

pub enum LocalExtensionKind {
	dev
	installed
}

pub enum SourceKind {
	dev
	installed
	remote
}

pub enum Provides {
	themes
	icon_themes
	languages
	grammars
	language_servers
	context_servers
	agent_servers
	slash_commands
	indexed_docs_providers
	snippets
	debug_adapters
}

pub struct Feature {
pub:
	kind       Provides
	deprecated bool
}

pub struct Manifest {
pub:
	id              arc.Arc[string]
	name            string
	version         arc.Arc[string]
	description     ?string
	authors         []string
	repository      ?string
	features        []Feature
	context_servers []string
	schema_version  u64
}

pub struct Metadata {
pub:
	id             arc.Arc[string]
	manifest       arc.Arc[Manifest]
	download_count u64
}

pub struct PublishedExtensionState implements IClone {
pub:
	overridden bool
	status     ExtensionStatus
}

pub struct CardSource implements IClone {
pub:
	kind      SourceKind
	state     PublishedExtensionState
	downloads u64
}

pub struct CardDetails {
pub:
	id                arc.Arc[string]
	name              string
	version           arc.Arc[string]
	description       ?string
	authors           string
	repository_url    ?string
	provided_features []string
	source            CardSource
pub mut:
	repository_icon string = 'Link'
}

pub enum Operation {
	install
	upgrade
	remove
}

pub struct ElementId implements IClone {
pub:
	name      string
	operation ?Operation
}

pub enum CommandKind {
	none
	rebuild
	uninstall
	configure
	install
	upgrade
	repository
	menu
}

pub struct Command {
pub:
	kind      CommandKind
	id        arc.Arc[string]
	versions  []arc.Arc[string]
	manifests []arc.Arc[Manifest]
	is_dev    bool
}

pub struct Button {
pub:
	id      ElementId
	label   string
	command Command
pub mut:
	style    string
	color    string
	icon     string
	disabled bool
	tooltip  ?string
}

pub struct Menu {
pub:
	id u64
}

pub struct MenuOwner {
pub:
	id   u64
	data string
}

pub struct MenuFactory implements Owned {
pub:
	owner arc.Arc[MenuOwner]
	build fn (&MenuOwner, arc.Arc[string], string, mut Store) ?Menu @[required]
}

pub interface Store {
	is_dev_extension(id &string) bool
	extension_status(id &string) ExtensionStatus
	is_version_compatible(extension &Metadata) bool
	extension_manifest(id &string) ?arc.Arc[Manifest]
	events_available() bool
mut:
	telemetry(event string, fields map[string]string)
	uninstall_detached_and_log(id arc.Arc[string])
	rebuild_dev_extension(id arc.Arc[string])
	install_latest_extension(id arc.Arc[string])
	upgrade_detached_and_log(id arc.Arc[string], version arc.Arc[string])
	configure_requested(manifest arc.Arc[Manifest])
	open_url(url string)
}

pub fn published_state(extension_id &string, store &Store) PublishedExtensionState {
	if store.is_dev_extension(extension_id) { return PublishedExtensionState{ overridden: true } }
	return PublishedExtensionState{ status: store.extension_status(extension_id) }
}

pub fn (source &CardSource) installed_version(latest &arc.Arc[string]) ?arc.Arc[string] {
	if source.kind == .remote && !source.state.overridden && source.state.status.kind == .installed && source.state.status.version != *latest.get() {
		return arc.new(source.state.status.version.clone())
	}
	return none
}

pub fn (source &CardSource) download_count() ?u64 {
	return if source.kind == .remote { ?u64(source.downloads) } else { ?u64(none) }
}

pub fn (source &CardSource) is_dev() bool { return source.kind == .dev }

pub fn (source &CardSource) is_overridden() bool {
	return source.kind == .remote && source.state.overridden
}

pub struct ExtensionCard {
pub:
	actions []Button
pub mut:
	details CardDetails
	context []MenuFactory
}

pub fn for_dev(extension arc.Arc[Manifest], store &Store) ExtensionCard {
	status := store.extension_status(extension.get().id.get())
	return manifest(extension, &status, .dev)
}

pub fn for_installed(extension arc.Arc[Manifest], store &Store) ExtensionCard {
	status := store.extension_status(extension.get().id.get())
	return manifest(extension, &status, .installed)
}

pub fn for_remote(extension &Metadata, store &Store) ExtensionCard {
	state := published_state(extension.id.get(), store)
	return remote(extension, state, store)
}

pub fn manifest(extension arc.Arc[Manifest], status &ExtensionStatus, kind LocalExtensionKind) ExtensionCard {
	actions := actions_for_manifest_extension(&extension, status, kind)
	value := extension.get()
	return ExtensionCard{
		details: CardDetails{
			id:                value.id.clone()
			name:              value.name.clone()
			version:           value.version.clone()
			description:       manifest_description(value)
			authors:           value.authors.join(', ')
			repository_url:    manifest_repository(value)
			provided_features: provided_feature_labels(&value.features)
			source:            CardSource{
				kind: if kind == .dev {
					SourceKind.dev
				} else {
					SourceKind.installed
				}
			}
		}
		actions: actions
	}
}

pub fn remote(extension &Metadata, state PublishedExtensionState, store &Store) ExtensionCard {
	actions := actions_for_remote_extension(extension, &state, store)
	value := extension.manifest.get()
	return ExtensionCard{ details: CardDetails{ id: extension.id.clone(), name: value.name.clone(), version: value.version.clone(), description: manifest_description(value), authors: value.authors.join(', '), repository_url: value.repository or { '' }, provided_features: provided_feature_labels(&value.features), source: CardSource{ kind: .remote, state: state, downloads: extension.download_count } }, actions: actions }
}

fn manifest_description(value &Manifest) ?string {
	if text := value.description { return text.clone() }
	return none
}

fn manifest_repository(value &Manifest) ?string {
	if text := value.repository { return text.clone() }
	return none
}

pub fn disables_actions(status &ExtensionStatus) bool {
	return status.kind in [.installing, .upgrading, .removing]
}

pub fn button_id(extension_id &arc.Arc[string], operation Operation) ElementId {
	return ElementId{ name: extension_id.get().clone(), operation: operation }
}

pub fn uninstall_button(extension_id &arc.Arc[string], is_dev bool) Button {
	return Button{ id: button_id(extension_id, .remove), label: 'Uninstall', command: Command{ kind: .uninstall, id: extension_id.clone(), is_dev: is_dev } }
}

pub fn configure_button(extension_id &arc.Arc[string], manifest_value ?&arc.Arc[Manifest]) Button {
	if value := manifest_value {
		return Button{ id: ElementId{ name: 'configure-${*extension_id.get()}' }, label: 'Configure', command: Command{ kind: .configure, id: extension_id.clone(), manifests: [value.clone()] } }
	}
	return Button{ id: ElementId{ name: 'configure-${*extension_id.get()}' }, label: 'Configure', command: Command{ kind: .configure, id: extension_id.clone() } }
}

pub fn actions_for_manifest_extension(extension &arc.Arc[Manifest], status &ExtensionStatus, kind LocalExtensionKind) []Button {
	mut actions := []Button{}
	fill_manifest_actions(extension, status, kind, mut actions)
	return actions
}

fn fill_manifest_actions(extension &arc.Arc[Manifest], status &ExtensionStatus, kind LocalExtensionKind, mut actions []Button) {
	dev := kind == .dev
	id := &extension.get().id
	if dev {
		actions << Button{ id: ElementId{ name: 'rebuild-${*id.get()}' }, label: 'Rebuild', color: 'Accent', disabled: disables_actions(status), command: Command{ kind: .rebuild, id: id.clone() } }
	}
	mut uninstall := uninstall_button(id, dev)
	uninstall.disabled = disables_actions(status)
	if dev { uninstall.color = 'Accent' } else { uninstall.style = 'OutlinedGhost' }
	if dev {
		actions << uninstall
		if extension.get().context_servers.len > 0 {
			mut configure := configure_button(id, extension)
			configure.disabled = disables_actions(status)
			configure.color = 'Accent'
			actions << configure
		}
	} else {
		if extension.get().context_servers.len > 0 {
			mut configure := configure_button(id, extension)
			configure.disabled = disables_actions(status)
			configure.style = 'OutlinedGhost'
			actions << configure
		}
		actions << uninstall
	}
}

pub fn install_button(extension_id &arc.Arc[string]) Button {
	return Button{ id: button_id(extension_id, .install), label: 'Install', style: 'TintedAccent', icon: 'Download:Small:Muted', command: Command{ kind: .install, id: extension_id.clone() } }
}

pub fn actions_for_remote_extension(extension &Metadata, state &PublishedExtensionState, store &Store) []Button {
	mut actions := []Button{}
	fill_remote_actions(extension, state, store, mut actions)
	return actions
}

fn fill_remote_actions(extension &Metadata, state &PublishedExtensionState, store &Store, mut actions []Button) {
	mut configurable := false
	for feature in extension.manifest.get().features {
		if feature.kind == .context_servers {
			configurable = true
			break
		}
	}
	if state.overridden || state.status.kind in [.not_installed, .installing] {
		mut install := install_button(&extension.id)
		install.disabled = state.overridden || disables_actions(&state.status)
		actions << install
		return
	}
	mut uninstall := uninstall_button(&extension.id, false)
	uninstall.style = 'OutlinedGhost'
	uninstall.disabled = disables_actions(&state.status)
	if state.status.kind in [.upgrading, .removing] {
		if state.status.kind == .upgrading {
			actions << Button{ id: button_id(&extension.id, .upgrade), label: 'Upgrade', disabled: true, command: Command{ kind: .none, id: extension.id.clone() } }
		}
		if configurable {
			mut configure := configure_button(&extension.id, none)
			configure.disabled = true
			actions << configure
		}
	} else if state.status.kind == .installed {
		if state.status.version != *extension.manifest.get().version.get() {
			compatible := store.is_version_compatible(extension)
			mut upgrade := Button{ id: button_id(&extension.id, .upgrade), label: 'Upgrade', style: 'TintedAccent', disabled: !compatible, command: Command{ kind: .upgrade, id: extension.id.clone(), versions: [extension.manifest.get().version.clone()] } }
			if !compatible {
				upgrade.tooltip = 'v${*extension.manifest.get().version.get()} is not compatible with this version of Zed.'
			}
			actions << upgrade
		}
		if configurable {
			mut configure := configure_button(&extension.id, none)
			configure.style = 'OutlinedGhost'
			actions << configure
		}
	}
	actions << uninstall
}

pub fn activate(button &Button, mut store Store) {
	if button.disabled { return }
	command := &button.command
	match command.kind {
		.none, .repository, .menu {}
		.rebuild { store.rebuild_dev_extension(command.id.clone()) }
		.uninstall {
			if !command.is_dev {
				store.telemetry('Extension Uninstalled', {
					'extension_id': command.id.get().clone()
				})
			}
			store.uninstall_detached_and_log(command.id.clone())
		}
		.install {
			store.telemetry('Extension Installed', map[string]string{})
			store.install_latest_extension(command.id.clone())
		}
		.upgrade {
			if command.versions.len == 0 { return }
			version := &command.versions[0]
			store.telemetry('Extension Installed', {
				'extension_id': command.id.get().clone()
				'version':      version.get().clone()
			})
			store.upgrade_detached_and_log(command.id.clone(), version.clone())
		}
		.configure { configure_extension(command, mut store) }
	}
}

fn configure_extension(command &Command, mut store Store) {
	if command.manifests.len > 0 {
		provided := &command.manifests[0]
		if store.events_available() { store.configure_requested(provided.clone()) }
		return
	}
	if loaded := store.extension_manifest(command.id.get()) {
		if store.events_available() { store.configure_requested(loaded.clone()) }
	}
}

pub fn repository_icon(card ExtensionCard, icon string) ExtensionCard {
	mut result := card
	result.details.repository_icon = icon
	return result
}

pub fn context_menu(card ExtensionCard, builder MenuFactory) ExtensionCard {
	mut result := card
	result.context = [builder]
	return result
}

pub fn provided_feature_labels(provides &[]Feature) []string {
	mut labels := []string{}
	for feature in provides {
		if !feature.deprecated { labels << extension_provides_label(feature.kind) }
	}
	return labels
}

pub fn extension_provides_label(provides Provides) string {
	return match provides {
		.themes { 'Themes' }
		.icon_themes { 'Icon Themes' }
		.languages { 'Languages' }
		.grammars { 'Grammars' }
		.language_servers { 'Language Servers' }
		.context_servers { 'MCP Servers' }
		.agent_servers { 'Agent Servers' }
		.slash_commands { 'Slash Commands' }
		.indexed_docs_providers { 'Indexed Docs Providers' }
		.snippets { 'Snippets' }
		.debug_adapters { 'Debug Adapters' }
	}
}

pub fn scope() string { return 'DataDisplay' }

pub fn description() string {
	return "A card that displays an extension's details, installation state, and available actions."
}

pub struct Node {
pub:
	kind         string
	id           string
	text         string
	style        string
	command      CommandKind
	action_index int = -1
	button_id    ElementId
	icon         string
	tooltip      string
	children     []Node
}

pub struct RenderedCard {
pub:
	card ExtensionCard
	tree Node
}

pub fn render(card ExtensionCard) RenderedCard {
	tree := render_tree(&card)
	return RenderedCard{ tree: tree, card: card }
}

fn installed_label(source &CardSource, version &arc.Arc[string]) ?string {
	installed := source.installed_version(version) or { return none }
	return '(v${*installed.get()} installed)'
}

fn render_tree(card &ExtensionCard) Node {
	details := &card.details
	mut heading := []Node{cap: 4}
	heading << Node{ kind: 'Headline', text: details.name.clone(), style: 'Small' }
	heading << Node{
		kind:  'Headline'
		text:  'v${*details.version.get()}${if details.source.is_dev() {
			' (dev)'
		} else {
			''
		}}'
		style: 'XSmall Muted'
	}
	if label := installed_label(&details.source, &details.version) {
		heading << Node{ kind: 'Headline', text: label, style: 'XSmall' }
	}
	if details.provided_features.len > 0 {
		mut chips := []Node{}
		for feature in details.provided_features {
			chips << Node{ kind: 'Chip', text: feature.clone() }
		}
		heading << Node{ kind: 'Row', style: 'gap-1', children: chips }
	}
	mut buttons := []Node{}
	for index in 0 .. card.actions.len {
		button := &card.actions[index]
		buttons << Node{
			kind:         'Button'
			text:         button.label.clone()
			style:        '${button.style} ${button.color} ${if button.disabled {
				'disabled'
			} else {
				''
			}}'
			command:      button.command.kind
			action_index: index
			button_id:    button.id.clone()
			icon:         button.icon.clone()
			tooltip:      button.tooltip or { '' }
		}
	}
	mut middle := []Node{}
	if description_text := details.description {
		middle << Node{ kind: 'Label', text: description_text.clone(), style: 'Small Default truncate' }
	}
	if count := details.source.download_count() {
		middle << Node{ kind: 'Label', text: 'Downloads: ${format_number_with_commas(count)}', style: 'Small' }
	}
	mut links := []Node{}
	if url := details.repository_url {
		links << Node{ kind: 'IconButton', id: 'repository-${*details.id.get()}', text: 'Visit Extension Repository', style: '${details.repository_icon} Small tooltip-meta:${url}', command: .repository }
	}
	if card.context.len > 0 {
		links << Node{ kind: 'PopoverMenu', id: 'more-${*details.id.get()}', style: 'Ellipsis Small TopRight offset(0,2)', command: .menu }
	}
	mut children := [
		Node{
			kind:     'Row'
			style:    'gap-2 justify-between'
			children: [
				Node{ kind: 'Row', style: 'shrink-1 min-w-0 overflow-hidden nowrap gap-2', children: heading },
				Node{ kind: 'Row', style: 'shrink-0 gap-1', children: buttons },
			]
		},
		Node{ kind: 'Row', style: 'gap-2 justify-between', children: middle },
		Node{
			kind:     'Row'
			style:    'min-w-0 full-width justify-between'
			children: [
				Node{
					kind:     'Row'
					style:    'min-w-0 gap-1'
					children: [
						Node{ kind: 'Icon', text: 'Person', style: 'XSmall Muted' },
						Node{ kind: 'Label', text: details.authors.clone(), style: 'Small Muted truncate' },
					]
				},
				Node{ kind: 'Row', style: 'gap-1 shrink-0', children: links },
			]
		},
	]
	if details.source.is_overridden() {
		children << Node{ kind: 'Overlay', text: 'Overridden by dev extension.', style: 'absolute top-0 left-0 full-size block-mouse-except-scroll cursor-default justify-center elevated-surface alpha(0.8)' }
	}
	return Node{ kind: 'Div', style: 'full-width', children: [Node{ kind: 'Column', style: 'mt-4 full-width height(px-to-rem:110) p-3 gap-2 elevated-surface opacity(0.5) border-1 border-variant rounded-md', children: children }] }
}

pub fn activate_rendered(rendered &RenderedCard, command CommandKind, index int, mut store Store) ?Menu {
	if rendered.card.details.source.is_overridden() { return none }
	if command == .repository {
		if url := rendered.card.details.repository_url { store.open_url(url.clone()) }
		return none
	}
	if command == .menu {
		if rendered.card.context.len > 0 {
			factory := &rendered.card.context[0]
			return factory.build(factory.owner.get(), rendered.card.details.id.clone(), rendered.card.details.authors.clone(), mut store)
		}
		return none
	}
	if index >= 0 && index < rendered.card.actions.len {
		activate(&rendered.card.actions[index], mut store)
	}
	return none
}

fn format_number_with_commas(number u64) string {
	digits := number.str()
	mut out := ''
	for i in 0 .. digits.len {
		if i > 0 && (digits.len - i) % 3 == 0 { out += ',' }
		out += digits[i].ascii_str()
	}
	return out
}

pub struct PreviewExample {
pub:
	title string
	card  ExtensionCard
}

pub fn remote_extension(id string, name string, version string, description_text string, count u64, provides []Feature) Metadata {
	identity := arc.new(id)
	return Metadata{ id: identity.clone(), manifest: arc.new(Manifest{ id: identity, name: name, version: arc.new(version), description: description_text, authors: ['Zed Industries'], repository: 'https://github.com/zed-industries/zed', schema_version: 1, features: provides }), download_count: count }
}

pub fn dev_extension() arc.Arc[Manifest] {
	// Fake ID which will never be accepted during publishing
	return arc.new(Manifest{ id: arc.new('zed-demo-theme'.clone()), name: 'Local Theme', version: arc.new('0.1.0'.clone()), schema_version: 0, description: 'A locally installed extension under development.', repository: 'https://github.com/zed-industries/zed', authors: ['Extension Developer'] })
}

pub struct Preview {
pub:
	style    string
	examples []PreviewExample
}

pub fn preview(store &Store) Preview {
	toml := remote_extension('preview-toml', 'TOML', '0.6.2', 'TOML language support.', 482391, [Feature{ kind: .languages }])
	python := remote_extension('preview-python', 'Python', '0.5.1', 'Python language support powered by basedpyright.', 1284613, [
		Feature{ kind: .languages },
		Feature{ kind: .language_servers },
		Feature{ kind: .context_servers },
	])
	rust := remote_extension('preview-rust', 'Rust', '0.4.0', 'Rust language support powered by rust-analyzer.', 2947028, [
		Feature{ kind: .languages },
		Feature{ kind: .language_servers },
	])
	dev := dev_extension()
	local := remote_extension('preview-overridden-theme', 'Local Theme', '1.3.0', 'The published version of a locally developed extension.', 36512, [Feature{ kind: .themes }])
	return Preview{
		style:    'w-128 example-group'
		examples: [
			PreviewExample{ title: 'Available to Install', card: remote(&toml, PublishedExtensionState{ status: ExtensionStatus{ kind: .not_installed } }, store) },
			PreviewExample{ title: 'Installed', card: remote(&python, PublishedExtensionState{ status: ExtensionStatus{ kind: .installed, version: '0.5.1' } }, store) },
			PreviewExample{ title: 'Update Available', card: remote(&rust, PublishedExtensionState{ status: ExtensionStatus{ kind: .installed, version: '0.3.1' } }, store) },
			PreviewExample{ title: 'Development Extension', card: manifest(dev, &ExtensionStatus{ kind: .installed, version: '0.1.0' }, .dev) },
			PreviewExample{ title: 'Overridden by Development Extension', card: remote(&local, PublishedExtensionState{ overridden: true }, store) },
		]
	}
}
