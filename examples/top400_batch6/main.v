// SPDX-License-Identifier: GPL-3.0-or-later
// Link every production declaration in the ten translated modules.
// Native services are supplied by the required integration contracts.
module main

import agentthreadimport
import agentuiinit
import editormovement
import googleaiclient
import linuxsandboxpolicy
import lsplocations
import opencodeprovider
import projectsemantics
import utilcore
import xaisubscribed

fn main() {
	assert sizeof(agentthreadimport.ThreadMetadata) > 0
	assert sizeof(agentuiinit.AuthorizeToolCall) > 0
	assert sizeof(editormovement.Point) > 0
	assert sizeof(googleaiclient.GenerateContentRequest) > 0
	assert sizeof(linuxsandboxpolicy.SandboxPolicy) > 0
	assert sizeof(lsplocations.LocationMatch) > 0
	assert sizeof(opencodeprovider.OpenCodeSettings) > 0
	assert sizeof(projectsemantics.Legend) > 0
	assert sizeof(utilcore.UsizeRange) > 0
	assert sizeof(xaisubscribed.Credentials) > 0
	println('Ten more top400 ownership modules from ranks <=300 linked successfully.')
}
