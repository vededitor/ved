// SPDX-License-Identifier: GPL-3.0-or-later
module lspcore

import x.json2

pub const semantic_token_types = ['namespace', 'class', 'enum', 'interface', 'struct', 'typeParameter',
	'type', 'parameter', 'variable', 'property', 'enumMember', 'decorator', 'function', 'method',
	'macro', 'label', 'comment', 'string', 'keyword', 'number', 'regexp', 'operator', 'modifier',
	'event', 'lifetime']
pub const semantic_token_modifiers = ['declaration', 'definition', 'readonly', 'static', 'deprecated',
	'abstract', 'async', 'modification', 'documentation', 'defaultLibrary', 'constant']

// All explicitly populated SDK capability fields from the pinned source are
// retained. Unspecified SDK option fields have their normal absent defaults.
pub fn client_capabilities(pull_diagnostics bool, augments_syntax_tokens bool) string {
	workspace_diagnostics := if pull_diagnostics {
		'"diagnostics":{"refreshSupport":true},'
	} else {
		''
	}
	document_diagnostics := if pull_diagnostics {
		'"diagnostic":{"dynamicRegistration":true,"relatedDocumentSupport":true,"markupMessageSupport":true},'
	} else {
		''
	}
	return '{"general":{"positionEncodings":["utf-16"]},"workspace":{${workspace_diagnostics}"configuration":true,"didChangeWatchedFiles":{"dynamicRegistration":true,"relativePatternSupport":true},"didChangeConfiguration":{"dynamicRegistration":true},"workspaceFolders":true,"symbol":{"dynamicRegistration":true},"inlayHint":{"refreshSupport":true},"codeLens":{"refreshSupport":true},"workspaceEdit":{"resourceOperations":["create","rename","delete"],"documentChanges":true,"snippetEditSupport":true},"fileOperations":{"dynamicRegistration":true,"didRename":true,"willRename":true},"applyEdit":true,"executeCommand":{"dynamicRegistration":true},"semanticTokens":{"refreshSupport":true}},"textDocument":{${document_diagnostics}"definition":{"linkSupport":true,"dynamicRegistration":true},"documentHighlight":{"dynamicRegistration":true},"codeAction":{"codeActionLiteralSupport":{"codeActionKind":{"valueSet":["refactor","quickfix","source"]}},"dataSupport":true,"resolveSupport":{"properties":["kind","diagnostics","isPreferred","disabled","edit","command"]},"dynamicRegistration":true},"completion":{"completionItem":{"snippetSupport":true,"resolveSupport":{"properties":["additionalTextEdits","command","detail","documentation"]},"deprecatedSupport":true,"tagSupport":{"valueSet":[1]},"insertReplaceSupport":true,"labelDetailsSupport":true,"insertTextModeSupport":{"valueSet":[1,2]},"documentationFormat":["markdown","plaintext"]},"insertTextMode":2,"completionList":{"itemDefaults":["commitCharacters","editRange","insertTextMode","insertTextFormat","data"]},"contextSupport":true,"dynamicRegistration":true},"rename":{"prepareSupport":true,"prepareSupportDefaultBehavior":1,"dynamicRegistration":true},"hover":{"contentFormat":["markdown"],"dynamicRegistration":true},"inlayHint":{"resolveSupport":{"properties":["textEdits","tooltip","label.tooltip","label.location","label.command"]},"dynamicRegistration":true},"semanticTokens":{"dynamicRegistration":true,"requests":{"full":{"delta":true}},"tokenTypes":["namespace","class","enum","interface","struct","typeParameter","type","parameter","variable","property","enumMember","decorator","function","method","macro","label","comment","string","keyword","number","regexp","operator","modifier","event","lifetime"],"tokenModifiers":["declaration","definition","readonly","static","deprecated","abstract","async","modification","documentation","defaultLibrary","constant"],"formats":["relative"],"overlappingTokenSupport":true,"multilineTokenSupport":true,"serverCancelSupport":true,"augmentsSyntaxTokens":${augments_syntax_tokens}},"publishDiagnostics":{"relatedInformation":true,"versionSupport":true,"dataSupport":true,"tagSupport":{"valueSet":[1,2]},"codeDescriptionSupport":true},"formatting":{"dynamicRegistration":true},"rangeFormatting":{"dynamicRegistration":true},"onTypeFormatting":{"dynamicRegistration":true},"signatureHelp":{"signatureInformation":{"documentationFormat":["markdown","plaintext"],"parameterInformation":{"labelOffsetSupport":true},"activeParameterSupport":true},"dynamicRegistration":true},"synchronization":{"didSave":true,"dynamicRegistration":true},"codeLens":{"dynamicRegistration":true},"callHierarchy":{"dynamicRegistration":true},"documentSymbol":{"hierarchicalDocumentSymbolSupport":true,"dynamicRegistration":true},"colorProvider":{"dynamicRegistration":true},"documentLink":{"dynamicRegistration":true,"tooltipSupport":true},"foldingRange":{"dynamicRegistration":true,"lineFoldingOnly":false,"foldingRange":{"collapsedText":true},"foldingRangeKind":{"valueSet":["comment","region","imports"]}},"filters":{"relativePatternSupport":true}},"experimental":{"serverStatusNotification":true,"localDocs":true},"window":{"workDoneProgress":true,"showMessage":{"messageActionItem":{"additionalPropertiesSupport":true}},"showDocument":{"support":true}}}'
}

pub fn (server &LanguageServer) default_initialize_params(pull_diagnostics bool, augments_syntax_tokens bool) InitializeParams {
	uris := server.workspace_folders()
	mut folders := []WorkspaceFolder{}
	for i in 0 .. uris.len {
		folders << workspace_folder_for_uri(uris[i].clone(), &server.platform)
	}
	root_path := if native := server.platform.native().uri_file_path(&server.root_uri) {
		server.platform.native().path_lossy(&native)
	} else {
		drop_owned(err)
		server.platform.native().uri_path(&server.root_uri)
	}
	mut client := []ClientInfo{}
	if info := server.platform.native().client_info() { client << info }
	return InitializeParams{ process_id: server.platform.native().process_id(), root_path: root_path, root_uri: server.root_uri.clone(), capabilities: client_capabilities(pull_diagnostics, augments_syntax_tokens), workspace_folders: folders, client_info: client }
}

pub fn (params &InitializeParams) encode() string {
	options := if params.initialization_options.len > 0 {
		',"initializationOptions":${params.initialization_options[0]}'
	} else {
		''
	}
	client := if params.client_info.len > 0 {
		',"clientInfo":${json2.encode(params.client_info[0])}'
	} else {
		''
	}
	return '{"processId":${params.process_id},"rootPath":${json2.encode(params.root_path)},"rootUri":${json2.encode(params.root_uri)},"capabilities":${params.capabilities},"workspaceFolders":${json2.encode(params.workspace_folders)}${options}${client}}'
}
