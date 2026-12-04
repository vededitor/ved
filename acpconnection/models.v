// SPDX-License-Identifier: GPL-3.0-or-later
module acpconnection

pub enum ModelIconKind {
	named
	path
}

pub struct AgentModelIcon implements Owned {
pub:
	kind  ModelIconKind
	value SharedText
}

pub struct DisabledReason implements Owned {
pub:
	code        string
	description string
}

pub struct AgentModelInfo implements Owned {
pub:
	id          AgentModelId
	name        SharedText
	description []SharedText
	icon        []AgentModelIcon
	is_latest   bool
	cost        []SharedText
	disabled    []DisabledReason
}

pub struct AgentModelGroupName implements Owned {
pub:
	value SharedText
}

pub struct AgentModelGroup implements Owned {
pub:
	name   AgentModelGroupName
	models []AgentModelInfo
}

pub enum ModelListKind {
	flat
	grouped
}

pub struct AgentModelList implements Owned {
pub:
	kind   ModelListKind
	models []AgentModelInfo
	groups []AgentModelGroup
}

pub fn (list &AgentModelList) is_empty() bool {
	return match list.kind {
		.flat { list.models.len == 0 }
		.grouped { list.groups.len == 0 }
	}
}
