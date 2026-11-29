module workspace

pub struct ProjectItemOpenReply implements IClone {
pub mut:
	accepted    bool
	pending     bool
	item        ?Item
	entry_id    ?u64
	error       string
	error_code  string
	abs_path    ?string
	is_file     bool
	broken_item ?Item
}

pub struct ProjectItemDescriptor implements IClone {
pub mut:
	item_type string
	view_type string
	responses map[string]ProjectItemOpenReply
}

pub struct ProjectItemRegistry implements IClone {
pub mut:
	by_type       map[string]ProjectItemDescriptor
	path_handlers []ProjectItemDescriptor
}

pub struct FollowableViewDescriptor implements IClone {
pub mut:
	view_type   string
	state_kind  string
	state_items map[string]Item
}

pub struct FollowableViewRegistry implements IClone {
pub mut:
	descriptors map[string]FollowableViewDescriptor
}

pub struct SerializableItemDescriptor implements IClone {
pub mut:
	item_type     string
	kind          string
	items         map[u64]Item
	errors        map[u64]string
	cleanup_error string
}

pub struct SerializableItemRegistry implements IClone {
pub mut:
	descriptors_by_kind map[string]SerializableItemDescriptor
	descriptors_by_type map[string]SerializableItemDescriptor
}

pub fn (mut registry ProjectItemRegistry) register(descriptor ProjectItemDescriptor) {
	registry.by_type[descriptor.item_type] = descriptor.clone()
	registry.path_handlers << descriptor.clone()
}

pub fn (registry &ProjectItemRegistry) open_path(project &Project, path ProjectPath, mut window Window, mut cx WorkspaceContext) !LoadedProjectItem {
	if loaded := project.path_loads[path.key()] {
		if loaded.error != '' { return error(loaded.error) }
		return loaded.clone()
	}
	// Registration order is significant: the most recently registered item gets
	// the first chance to handle a path, matching Rust's reverse find_map.
	for i := registry.path_handlers.len - 1; i >= 0; i-- {
		descriptor := registry.path_handlers[i]
		reply := descriptor.responses[path.key()] or { continue }
		if !reply.accepted { continue }
		cx.emit('project_item_try_open', project.id, {
			'path':   path.key()
			'type':   descriptor.item_type
			'window': window.id.str()
		})
		if reply.pending { return error('project item load pending') }
		if reply.error == '' {
			mut item := reply.item or { return error('opening project path ${path.path}: host did not provide a project item') }
			item.kind = descriptor.view_type.clone()
			cx.emit('build_project_item_view', item.id, {
				'project': project.id.str()
				'type':    descriptor.view_type
			})
			return LoadedProjectItem{ entry_id: reply.entry_id, item: item }
		}
		cx.log_error('Failed to open a project item: ${reply.error}')
		if reply.error_code == 'internal' && reply.is_file {
			if abs_path := reply.abs_path {
				if broken := reply.broken_item {
					mut item := broken.clone()
					if _ := project.worktree_for_id(path.worktree_id) {
						item.project_path = path.clone()
					}
					cx.emit('build_broken_project_item_view', item.id, {
						'path':  abs_path
						'local': project.local.str()
						'error': reply.error
					})
					return LoadedProjectItem{ item: item }
				}
			}
		}
		return error('opening project path ${reply.abs_path or { path.path }}: ${reply.error}')
	}
	return error('cannot open file ${path.path}')
}

pub fn (registry &ProjectItemRegistry) build_item(item Item, project &Project, pane ?Pane, mut window Window, mut cx WorkspaceContext) ?Item {
	descriptor := registry.by_type[item.kind] or { return none }
	mut result := item.clone()
	result.kind = descriptor.view_type.clone()
	pane_id := if p := pane { p.id } else { u64(0) }
	cx.emit('build_project_item_view', item.id, {
		'project': project.id.str()
		'pane':    pane_id.str()
		'type':    descriptor.view_type
		'window':  window.id.str()
	})
	return result
}

// Registered project items are tried starting with the most recently added.
pub fn register_project_item(descriptor ProjectItemDescriptor, mut cx WorkspaceContext) {
	cx.project_item_registry.register(descriptor)
}

pub fn FollowableViewRegistry.register(descriptor FollowableViewDescriptor, mut cx WorkspaceContext) {
	cx.followable_view_registry.descriptors[descriptor.view_type] = descriptor.clone()
}

pub fn FollowableViewRegistry.from_state_proto(workspace_id u64, view_id ViewId, state ?string, mut window Window, mut cx WorkspaceContext) ?Item {
	serialized := state or { return none }
	for _, descriptor in cx.followable_view_registry.descriptors {
		if item := descriptor.state_items[serialized] {
			mut result := item.clone()
			result.view_id = view_id
			result.followable = true
			cx.emit('followable_item_from_state', workspace_id, {
				'type':   descriptor.view_type
				'state':  serialized
				'window': window.id.str()
			})
			return result
		}
	}
	return none
}

pub fn FollowableViewRegistry.to_followable_view(view Item, cx &WorkspaceContext) ?Item {
	if view.kind !in cx.followable_view_registry.descriptors { return none }
	mut result := view.clone()
	result.followable = true
	return result
}

pub fn SerializableItemRegistry.deserialize(item_kind string, project &Project, workspace_id u64, database_id WorkspaceId, item_id u64, mut window Window, mut cx WorkspaceContext) !Item {
	descriptor := SerializableItemRegistry.descriptor(item_kind.clone(), cx) or { return error('cannot deserialize ${item_kind}, descriptor not found') }
	cx.emit('deserialize_registered_item', workspace_id, {
		'kind':        item_kind.clone()
		'project':     project.id.str()
		'database_id': database_id.value.str()
		'item_id':     item_id.str()
		'window':      window.id.str()
	})
	if message := descriptor.errors[item_id] { return error(message) }
	return descriptor.items[item_id] or { return error('cannot deserialize ${item_kind}: host has not provided item ${item_id}') }
}

pub fn SerializableItemRegistry.cleanup(item_kind string, workspace_id WorkspaceId, loaded_items []u64, mut window Window, mut cx WorkspaceContext) ! {
	descriptor := SerializableItemRegistry.descriptor(item_kind.clone(), cx) or { return error('cannot cleanup ${item_kind}, descriptor not found') }
	cx.emit('cleanup_registered_items', u64(workspace_id.value), {
		'kind':         item_kind.clone()
		'loaded_items': loaded_items.str()
		'window':       window.id.str()
	})
	if descriptor.cleanup_error != '' { return error(descriptor.cleanup_error) }
}

pub fn SerializableItemRegistry.view_to_serializable_item_handle(view Item, cx &WorkspaceContext) ?Item {
	if view.kind !in cx.serializable_item_registry.descriptors_by_type { return none }
	mut result := view.clone()
	result.serializable = true
	return result
}

pub fn SerializableItemRegistry.descriptor(item_kind string, cx &WorkspaceContext) ?SerializableItemDescriptor {
	serialized_descriptor := cx.serializable_item_registry.descriptors_by_kind[item_kind] or { return none }
	return serialized_descriptor.clone()
}

pub fn register_serializable_item(descriptor SerializableItemDescriptor, mut cx WorkspaceContext) {
	cx.serializable_item_registry.descriptors_by_kind[descriptor.kind] = descriptor.clone()
	cx.serializable_item_registry.descriptors_by_type[descriptor.item_type] = descriptor.clone()
}
