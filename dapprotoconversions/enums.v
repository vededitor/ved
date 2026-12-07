module dapprotoconversions

pub fn (value ScopePresentationHint) to_proto() DapScopePresentationHint {
 return match value {
  .locals { DapScopePresentationHint.locals }
  .arguments { DapScopePresentationHint.arguments }
  .registers { DapScopePresentationHint.registers }
  .return_value { DapScopePresentationHint.return_value }
  .unknown { DapScopePresentationHint.scope_unknown }
  .unsupported { panic('unreachable ScopePresentationHint variant') }
 }
}
pub fn scope_presentation_hint_from_proto(value DapScopePresentationHint) ScopePresentationHint {
 return match value {
  .locals { ScopePresentationHint.locals }
  .arguments { ScopePresentationHint.arguments }
  .registers { ScopePresentationHint.registers }
  .return_value { ScopePresentationHint.return_value }
  .scope_unknown { ScopePresentationHint.unknown }
 }
}
pub fn scope_presentation_hint_from_number(value int) ?DapScopePresentationHint {
 return match value {
  1 { DapScopePresentationHint.locals }
  0 { DapScopePresentationHint.arguments }
  2 { DapScopePresentationHint.registers }
  3 { DapScopePresentationHint.return_value }
  4 { DapScopePresentationHint.scope_unknown }
  else { none }
 }
}

pub fn (value SourcePresentationHint) to_proto() DapSourcePresentationHint {
 return match value {
  .normal { DapSourcePresentationHint.source_normal }
  .emphasize { DapSourcePresentationHint.emphasize }
  .deemphasize { DapSourcePresentationHint.deemphasize }
  .unknown { DapSourcePresentationHint.source_unknown }
 }
}
pub fn source_presentation_hint_from_proto(value DapSourcePresentationHint) SourcePresentationHint {
 return match value {
  .source_normal { SourcePresentationHint.normal }
  .emphasize { SourcePresentationHint.emphasize }
  .deemphasize { SourcePresentationHint.deemphasize }
  .source_unknown { SourcePresentationHint.unknown }
 }
}
pub fn source_presentation_hint_from_number(value int) ?DapSourcePresentationHint {
 return match value {
  0 { DapSourcePresentationHint.source_normal }
  1 { DapSourcePresentationHint.emphasize }
  2 { DapSourcePresentationHint.deemphasize }
  3 { DapSourcePresentationHint.source_unknown }
  else { none }
 }
}

pub fn (value ChecksumAlgorithm) to_proto() DapChecksumAlgorithm {
 return match value {
  .md5 { DapChecksumAlgorithm.md5 }
  .sha1 { DapChecksumAlgorithm.sha1 }
  .sha256 { DapChecksumAlgorithm.sha256 }
  .timestamp { DapChecksumAlgorithm.timestamp }
 }
}
pub fn checksum_algorithm_from_proto(value DapChecksumAlgorithm) ChecksumAlgorithm {
 return match value {
  .md5 { ChecksumAlgorithm.md5 }
  .sha1 { ChecksumAlgorithm.sha1 }
  .sha256 { ChecksumAlgorithm.sha256 }
  .timestamp { ChecksumAlgorithm.timestamp }
  .unspecified { panic('unreachable ChecksumAlgorithmUnspecified') }
 }
}
pub fn checksum_algorithm_from_number(value int) ?DapChecksumAlgorithm {
 return match value {
  1 { DapChecksumAlgorithm.md5 }
  2 { DapChecksumAlgorithm.sha1 }
  3 { DapChecksumAlgorithm.sha256 }
  4 { DapChecksumAlgorithm.timestamp }
  else { none }
 }
}

pub fn (value SteppingGranularity) to_proto() DapSteppingGranularity {
 return match value {
  .statement { DapSteppingGranularity.statement }
  .line { DapSteppingGranularity.line }
  .instruction { DapSteppingGranularity.instruction }
 }
}
pub fn stepping_granularity_from_proto(value DapSteppingGranularity) SteppingGranularity {
 return match value {
  .statement { SteppingGranularity.statement }
  .line { SteppingGranularity.line }
  .instruction { SteppingGranularity.instruction }
 }
}
pub fn stepping_granularity_from_number(value int) ?DapSteppingGranularity {
 return match value {
  0 { DapSteppingGranularity.statement }
  1 { DapSteppingGranularity.line }
  2 { DapSteppingGranularity.instruction }
  else { none }
 }
}

pub fn (value OutputEventCategory) to_proto() DapOutputCategory {
 return match value {
  .console { DapOutputCategory.console_output }
  .important { DapOutputCategory.important }
  .stdout { DapOutputCategory.stdout }
  .stderr { DapOutputCategory.stderr }
  .unknown { DapOutputCategory.unknown }
  .telemetry, .unsupported { DapOutputCategory.unknown }
 }
}
pub fn output_event_category_from_proto(value DapOutputCategory) OutputEventCategory {
 return match value {
  .console_output { OutputEventCategory.console }
  .important { OutputEventCategory.important }
  .stdout { OutputEventCategory.stdout }
  .stderr { OutputEventCategory.stderr }
  .unknown { OutputEventCategory.unknown }
 }
}
pub fn output_event_category_from_number(value int) ?DapOutputCategory {
 return match value {
  0 { DapOutputCategory.console_output }
  1 { DapOutputCategory.important }
  2 { DapOutputCategory.stdout }
  3 { DapOutputCategory.stderr }
  4 { DapOutputCategory.unknown }
  else { none }
 }
}

pub fn (value OutputEventGroup) to_proto() DapOutputEventGroup {
 return match value {
  .start { DapOutputEventGroup.start }
  .start_collapsed { DapOutputEventGroup.start_collapsed }
  .end { DapOutputEventGroup.end }
 }
}
pub fn output_event_group_from_proto(value DapOutputEventGroup) OutputEventGroup {
 return match value {
  .start { OutputEventGroup.start }
  .start_collapsed { OutputEventGroup.start_collapsed }
  .end { OutputEventGroup.end }
 }
}
pub fn output_event_group_from_number(value int) ?DapOutputEventGroup {
 return match value {
  0 { DapOutputEventGroup.start }
  1 { DapOutputEventGroup.start_collapsed }
  2 { DapOutputEventGroup.end }
  else { none }
 }
}

pub fn (value EvaluateArgumentsContext) to_proto() DapEvaluateContext {
 return match value {
  .variables { DapEvaluateContext.evaluate_variables }
  .watch { DapEvaluateContext.watch }
  .hover { DapEvaluateContext.hover }
  .repl { DapEvaluateContext.repl }
  .clipboard { DapEvaluateContext.clipboard }
  .unknown { DapEvaluateContext.evaluate_unknown }
  .unsupported { DapEvaluateContext.evaluate_unknown }
 }
}
pub fn evaluate_arguments_context_from_proto(value DapEvaluateContext) EvaluateArgumentsContext {
 return match value {
  .evaluate_variables { EvaluateArgumentsContext.variables }
  .watch { EvaluateArgumentsContext.watch }
  .hover { EvaluateArgumentsContext.hover }
  .repl { EvaluateArgumentsContext.repl }
  .clipboard { EvaluateArgumentsContext.clipboard }
  .evaluate_unknown { EvaluateArgumentsContext.unknown }
 }
}
pub fn evaluate_arguments_context_from_number(value int) ?DapEvaluateContext {
 return match value {
  4 { DapEvaluateContext.evaluate_variables }
  1 { DapEvaluateContext.watch }
  2 { DapEvaluateContext.hover }
  0 { DapEvaluateContext.repl }
  3 { DapEvaluateContext.clipboard }
  5 { DapEvaluateContext.evaluate_unknown }
  else { none }
 }
}

pub fn (value CompletionItemType) to_proto() DapCompletionItemType {
 return match value {
  .class_type { DapCompletionItemType.class_type }
  .color { DapCompletionItemType.color }
  .constructor { DapCompletionItemType.constructor }
  .customcolor { DapCompletionItemType.customcolor }
  .enum_type { DapCompletionItemType.enum_type }
  .field { DapCompletionItemType.field }
  .file { DapCompletionItemType.completion_item_file }
  .function { DapCompletionItemType.function }
  .interface_type { DapCompletionItemType.interface_type }
  .keyword { DapCompletionItemType.keyword }
  .method { DapCompletionItemType.method }
  .module_type { DapCompletionItemType.module_type }
  .property { DapCompletionItemType.property }
  .reference { DapCompletionItemType.reference }
  .snippet { DapCompletionItemType.snippet }
  .text { DapCompletionItemType.text }
  .unit { DapCompletionItemType.unit }
  .value { DapCompletionItemType.value }
  .variable { DapCompletionItemType.variable }
 }
}
pub fn completion_item_type_from_proto(value DapCompletionItemType) CompletionItemType {
 return match value {
  .class_type { CompletionItemType.class_type }
  .color { CompletionItemType.color }
  .constructor { CompletionItemType.constructor }
  .customcolor { CompletionItemType.customcolor }
  .enum_type { CompletionItemType.enum_type }
  .field { CompletionItemType.field }
  .completion_item_file { CompletionItemType.file }
  .function { CompletionItemType.function }
  .interface_type { CompletionItemType.interface_type }
  .keyword { CompletionItemType.keyword }
  .method { CompletionItemType.method }
  .module_type { CompletionItemType.module_type }
  .property { CompletionItemType.property }
  .reference { CompletionItemType.reference }
  .snippet { CompletionItemType.snippet }
  .text { CompletionItemType.text }
  .unit { CompletionItemType.unit }
  .value { CompletionItemType.value }
  .variable { CompletionItemType.variable }
 }
}
pub fn completion_item_type_from_number(value int) ?DapCompletionItemType {
 return match value {
  5 { DapCompletionItemType.class_type }
  15 { DapCompletionItemType.color }
  2 { DapCompletionItemType.constructor }
  19 { DapCompletionItemType.customcolor }
  11 { DapCompletionItemType.enum_type }
  3 { DapCompletionItemType.field }
  16 { DapCompletionItemType.completion_item_file }
  1 { DapCompletionItemType.function }
  6 { DapCompletionItemType.interface_type }
  12 { DapCompletionItemType.keyword }
  0 { DapCompletionItemType.method }
  7 { DapCompletionItemType.module_type }
  8 { DapCompletionItemType.property }
  17 { DapCompletionItemType.reference }
  13 { DapCompletionItemType.snippet }
  14 { DapCompletionItemType.text }
  9 { DapCompletionItemType.unit }
  10 { DapCompletionItemType.value }
  4 { DapCompletionItemType.variable }
  else { none }
 }
}

