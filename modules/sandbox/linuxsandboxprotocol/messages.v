// SPDX-License-Identifier: GPL-3.0-or-later
module linuxsandboxprotocol

import modules.sandbox.linuxsandboxpolicy as policy
import modules.sandbox.sandboxhelper
import modules.sandbox.sandboxnet

pub type SandboxId = u64
pub type RequestId = u64
pub type PromptId = u64

pub struct RequestMessage {
pub:
	id RequestId
	request Request
}

pub struct PromptReply {
pub:
	prompt PromptId
	allow bool
	remember []policy.WireRule
}

pub type ZedMessage = PromptReply | RequestMessage

pub struct CreateSandbox {
pub:
	sandbox SandboxId
	policy policy.WirePolicy
}

pub struct UpdatePolicy {
pub:
	sandbox SandboxId
	policy policy.WirePolicy
}

pub struct DestroySandbox {
pub:
	sandbox SandboxId
}

pub struct AttachExecution {
pub:
	sandbox SandboxId
}

pub type Request = AttachExecution | CreateSandbox | DestroySandbox | UpdatePolicy

pub struct ResponseMessage {
pub:
	id RequestId
	response Response
}

pub struct PromptRequest implements IClone {
pub:
	prompt PromptId
	sandbox SandboxId
	handler u64
	requests []policy.RequestedAccess
	pid int
	executable ?string
}

pub struct PromptCancelled {
pub:
	prompt PromptId
}

pub struct Denial implements IClone {
pub:
	requests []policy.RequestedAccess
	pid int
	executable ?string
}

pub struct Denied {
pub:
	sandbox SandboxId
	denial Denial
}

pub type SupervisorMessage = Denied | PromptCancelled | PromptRequest | ResponseMessage

pub struct OpenFile implements IClone {
pub:
	pid int
	path string
	read bool
	write bool
}

pub struct PolicyUpdated {
pub:
	still_open []OpenFile
}

pub struct Done {}

pub struct ResponseError {
pub:
	message string
}

pub type Response = Done | PolicyUpdated | ResponseError

pub type AttachInfo = sandboxhelper.AttachInfo
pub type HelperSetup = sandboxhelper.HelperSetup
pub type FactoryRequest = sandboxnet.FactoryRequest
pub type FactoryResponse = sandboxnet.FactoryResponse
