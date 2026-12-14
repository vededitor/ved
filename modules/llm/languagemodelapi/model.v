// SPDX-License-Identifier: GPL-3.0-or-later
// Translation of crates/language_model/src/language_model.rs.
module languagemodelapi

import math
import sync.arc

pub enum Speed { standard fast ultrafast }
pub enum ToolChoice { auto any none }
pub enum PromptCompactionStrategy { rebuild_prompt preserve_request_prefix }
pub struct ToolChoiceSupport {pub: auto bool any bool none bool}
pub const all_tool_choices = ToolChoiceSupport{auto:true,any:true,none:true}
pub fn (support &ToolChoiceSupport) supports(choice ToolChoice) bool {return match choice{.auto{support.auto}.any{support.any}.none{support.none}}}
pub struct DisabledReason implements IClone {pub: reason string}
pub fn disabled_reason(reason string) DisabledReason{return DisabledReason{reason:reason}}
pub struct EffortLevel implements IClone {pub: name string value string is_default bool supports_disabling_thinking ?bool}
pub enum CostKind { token_cost request_cost }
pub struct CostInfo {pub: kind CostKind input_token_cost_per_1m f64 output_token_cost_per_1m f64 cost_per_request f64}
pub fn (cost &CostInfo) to_shared_string() string {
 if cost.kind==.request_cost {return cost_value_to_string(cost.cost_per_request)+'×'}
 return cost_value_to_string(cost.input_token_cost_per_1m)+'$/'+cost_value_to_string(cost.output_token_cost_per_1m)+'$'
}
pub fn cost_value_to_string(cost f64) string {
 if math.abs(cost-math.trunc(cost))<2.220446049250313e-16{return '${cost:.0f}'}
 return '${cost:.2f}'
}

pub struct LanguageModel implements Owned, IClone {
pub mut:
 id_value string
 name_value string
 provider_id_value string
 provider_name_value string
 upstream_provider_id_value ?string
 upstream_provider_name_value ?string
 telemetry_id_value string
 is_latest_value bool
 disabled_reason_value ?DisabledReason
 requires_data_retention_value bool
 refusal_fallback_model_id_value ?string
 cost_info_value ?CostInfo
 supports_thinking_value bool
 supports_disabling_thinking_value bool = true
 supports_fast_mode_value bool
 supports_ultrafast_mode_value bool
 supports_system_prompt_updates_value bool
 supported_effort_levels_value arc.Arc[[]EffortLevel] @[required]
 supports_server_side_compaction_value bool
 supports_explicit_compaction_value bool
 supports_explicit_compaction_output_limit_value bool
 minimum_explicit_compaction_input_tokens_value ?u64
 prompt_compaction_strategy_value PromptCompactionStrategy
 supports_images_value bool
 supports_tools_value bool
 tool_choice_support_value ToolChoiceSupport
 supports_streaming_tools_value bool
 supports_split_token_display_value bool
 max_token_count_value u64
 max_input_tokens_value u64
 max_output_tokens_value ?u64
}

pub fn new_model(id string, name string, provider_id string, provider_name string, telemetry_id string, max_token_count u64) LanguageModel {
 return LanguageModel{id_value:id,name_value:name,provider_id_value:provider_id,provider_name_value:provider_name,telemetry_id_value:telemetry_id,max_token_count_value:max_token_count,max_input_tokens_value:max_token_count,supported_effort_levels_value:arc.new([]EffortLevel{})}
}
pub fn (model &LanguageModel) id() string {return model.id_value.clone()}
pub fn (model &LanguageModel) name() string {return model.name_value.clone()}
pub fn (model &LanguageModel) provider_id() string {return model.provider_id_value.clone()}
pub fn (model &LanguageModel) provider_name() string {return model.provider_name_value.clone()}
pub fn (model &LanguageModel) is_latest() bool {return model.is_latest_value}
pub fn (model &LanguageModel) requires_data_retention() bool {return model.requires_data_retention_value}
pub fn (model &LanguageModel) telemetry_id() string {return model.telemetry_id_value.clone()}
pub fn (model &LanguageModel) model_cost_info() ?CostInfo {return model.cost_info_value}
pub fn (model &LanguageModel) supports_thinking() bool {return model.supports_thinking_value}
pub fn (model &LanguageModel) supports_disabling_thinking() bool {return model.supports_disabling_thinking_value}
pub fn (model &LanguageModel) supports_fast_mode() bool {return model.supports_fast_mode_value}
pub fn (model &LanguageModel) supports_server_side_compaction() bool {return model.supports_server_side_compaction_value}
pub fn (model &LanguageModel) supports_explicit_compaction() bool {return model.supports_explicit_compaction_value}
pub fn (model &LanguageModel) supports_explicit_compaction_output_limit() bool {return model.supports_explicit_compaction_output_limit_value}
pub fn (model &LanguageModel) minimum_explicit_compaction_input_tokens() ?u64 {return model.minimum_explicit_compaction_input_tokens_value}
pub fn (model &LanguageModel) prompt_compaction_strategy() PromptCompactionStrategy {return model.prompt_compaction_strategy_value}
pub fn (model &LanguageModel) supports_images() bool {return model.supports_images_value}
pub fn (model &LanguageModel) supports_tools() bool {return model.supports_tools_value}
pub fn (model &LanguageModel) supports_streaming_tools() bool {return model.supports_streaming_tools_value}
pub fn (model &LanguageModel) supports_split_token_display() bool {return model.supports_split_token_display_value}
pub fn (model &LanguageModel) max_token_count() u64 {return model.max_token_count_value}
pub fn (model &LanguageModel) max_input_tokens() u64 {return model.max_input_tokens_value}
pub fn (model &LanguageModel) max_total_tokens() ?u64 {return model.max_token_count_value}
pub fn (model &LanguageModel) max_output_tokens() ?u64 {return model.max_output_tokens_value}
pub fn (model &LanguageModel) supported_effort_levels() []EffortLevel {return model.supported_effort_levels_value.get().clone()}

pub fn (model &LanguageModel) upstream_provider_id() string {if value:=model.upstream_provider_id_value{return value.clone()};return model.provider_id_value.clone()}
pub fn (model &LanguageModel) upstream_provider_name() string {if value:=model.upstream_provider_name_value{return value.clone()};return model.provider_name_value.clone()}
pub fn (model &LanguageModel) is_disabled() ?DisabledReason {if value:=model.disabled_reason_value{return value.clone()};return none}
pub fn (model &LanguageModel) refusal_fallback_model_id() ?string {if value:=model.refusal_fallback_model_id_value{return value.clone()};return none}
pub fn (model &LanguageModel) supports_disabling_thinking_at_effort(effort ?string) bool {
 for level in *model.supported_effort_levels_value.get() {
  matches:=if value:=effort{level.value==value}else{level.is_default}
  if matches{return level.supports_disabling_thinking or {model.supports_disabling_thinking_value}}
 }
 return model.supports_disabling_thinking_value
}
pub fn (model &LanguageModel) supports_speed(speed Speed) bool {return match speed{.standard{true}.fast{model.supports_fast_mode_value}.ultrafast{model.supports_ultrafast_mode_value}}}
pub fn (model &LanguageModel) default_effort_level() ?EffortLevel {for level in *model.supported_effort_levels_value.get(){if level.is_default{return level.clone()}};return none}
pub fn (model &LanguageModel) supports_tool_choice(choice ToolChoice) bool {return model.tool_choice_support_value.supports(choice)}
pub struct CompletionError implements IError {pub: provider string model string message string}
pub fn (failure &CompletionError) msg() string {return if failure.message.len>0{failure.message.clone()}else{'${failure.provider} no longer offers the model ${failure.model}'}}
pub fn (failure &CompletionError) code() int{return 1}
pub fn unavailable_error(model &LanguageModel) CompletionError {return CompletionError{provider:model.provider_name(),model:model.id()}}

pub struct NativeLease implements Drop {pub: id u64 release fn (u64) @[required]}
@[markused]
pub fn (mut lease NativeLease) drop(){lease.release(lease.id)}
pub struct Handle implements Owned, IClone, Drop {owner arc.Arc[NativeLease] @[required]}
pub fn handle(id u64,release fn (u64)) Handle{return Handle{owner:arc.new(NativeLease{id:id,release:release})}}
pub fn (h &Handle) clone() Handle{return Handle{owner:h.owner.clone()}}
pub fn (h &Handle) id() u64{return h.owner.get().id}
pub fn (h &'a Handle) borrow['a]() &'a NativeLease{return h.owner.get()}
@[markused]
pub fn (mut h Handle) drop(){h.owner.drop()}
fn ignore_release(_ u64){}
