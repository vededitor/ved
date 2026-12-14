// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelapi

pub struct TokenCount {pub: tokens ?u64}
pub struct Request implements Owned {pub: encoded string}
pub struct CompactionResult {pub: context string usage TokenUsage}
pub enum IconKind {icon svg}
pub struct IconOrSvg implements IClone {pub: kind IconKind value string}
pub fn default_icon() IconOrSvg{return IconOrSvg{kind:.icon,value:'ZedAssistant'}}
pub struct FastModeConfirmation {pub: title string message string}
pub enum DescriptionKind {api_key_url text}
pub struct InlineDescription implements IClone {pub: kind DescriptionKind value string}
pub struct ViewFactory implements Owned,IClone {pub: owner Handle @[required] create fn (&Handle,u64,u64) !Handle @[required]}
pub struct InlineProviderSettings {pub: title ?string description ?InlineDescription create_view ViewFactory @[required]}
pub struct SubPageProviderSettings {pub: description ?InlineDescription create_view ViewFactory @[required]}
pub fn new_sub_page(create_view ViewFactory) SubPageProviderSettings{return SubPageProviderSettings{create_view:create_view}}
pub fn (view SubPageProviderSettings) description(description InlineDescription) SubPageProviderSettings{return SubPageProviderSettings{description:description,create_view:view.create_view}}
pub struct ApiKeyConfiguration {pub: has_key bool is_from_env_var bool env_var_name string api_key_url string}
pub fn new_api_key_configuration(has_key bool,is_from_env_var bool,env_var_name string,api_key_url string) ApiKeyConfiguration{return ApiKeyConfiguration{has_key:has_key,is_from_env_var:is_from_env_var,env_var_name:env_var_name,api_key_url:api_key_url}}
pub type ProviderSettingsView = ApiKeyConfiguration | InlineProviderSettings | SubPageProviderSettings

// An async adapter awaits backend work before returning. It consumes the
// request; returned streams own their provider/future leases independently.
pub struct Client implements Owned {
pub:
 owner Handle @[required]
 stream_fn fn (&Handle,&LanguageModel,Request,u64) !CompletionStream = missing_stream
 count_fn fn (&Handle,&LanguageModel,Request,u64) !TokenCount = no_count
 compact_fn fn (&Handle,&LanguageModel,Request,u64) !CompactionResult = no_compact
 key_fn fn (&Handle,&LanguageModel,u64) ?string = no_key
}
fn missing_stream(_ &Handle,_ &LanguageModel,_ Request,_ u64) !CompletionStream{return error('missing provider stream_completion adapter')}
fn no_count(_ &Handle,_ &LanguageModel,_ Request,_ u64) !TokenCount{return TokenCount{}}
fn no_compact(_ &Handle,model &LanguageModel,_ Request,_ u64) !CompactionResult{return error('${model.provider_name_value} does not support explicit compaction')}
fn no_key(_ &Handle,_ &LanguageModel,_ u64) ?string{return none}
pub fn (client &Client) stream_completion(model &LanguageModel,request Request,cx u64) !CompletionStream{return client.stream_fn(&client.owner,model,request,cx)}
pub fn (client &Client) stream_completion_text(model &LanguageModel,request Request,cx u64) !LanguageModelTextStream{mut events:=client.stream_completion(model,request,cx)!;return text_stream(events)}
pub fn (client &Client) stream_completion_tool(model &LanguageModel,request Request,cx u64) !ToolUse{mut events:=client.stream_completion(model,request,cx)!;return first_complete_tool(mut events)}
pub fn (client &Client) count_input_tokens(model &LanguageModel,request Request,cx u64) !TokenCount{return client.count_fn(&client.owner,model,request,cx)}
pub fn (client &Client) compact(model &LanguageModel,request Request,cx u64) !CompactionResult{return client.compact_fn(&client.owner,model,request,cx)}
pub fn (client &Client) api_key(model &LanguageModel,cx u64) ?string{return client.key_fn(&client.owner,model,cx)}

pub struct Provider implements Owned {
pub:
 client Client @[required]
 id_value string
 name_value string
 icon_value IconOrSvg = default_icon()
 default_model_fn fn (&Handle,u64) ?LanguageModel = no_model
 default_fast_model_fn fn (&Handle,u64) ?LanguageModel = no_model
 models_fn fn (&Handle,u64) []LanguageModel = no_models
 recommended_fn fn (&Handle,u64) []LanguageModel = no_models
 authenticated_fn fn (&Handle,u64) bool = missing_authenticated
 authenticate_fn fn (&Handle,u64) ! = missing_authenticate
 refresh_fn fn (&Handle,u64) = no_refresh
 settings_fn fn (&Handle,u64) ?ProviderSettingsView = no_settings
 set_key_fn fn (&Handle,?string,u64) ! = no_set_key
 fast_confirmation_fn fn (&Handle,u64) ?FastModeConfirmation = no_confirmation
}
fn no_model(_ &Handle,_ u64) ?LanguageModel{return none}
fn no_models(_ &Handle,_ u64) []LanguageModel{return []LanguageModel{}}
fn missing_authenticated(_ &Handle,_ u64) bool{return false}
fn missing_authenticate(_ &Handle,_ u64) !{return error('missing provider authenticate adapter')}
fn no_refresh(_ &Handle,_ u64){}
fn no_settings(_ &Handle,_ u64) ?ProviderSettingsView{return none}
fn no_set_key(_ &Handle,_ ?string,_ u64) !{}
fn no_confirmation(_ &Handle,_ u64) ?FastModeConfirmation{return none}
pub fn (provider &Provider) id() string{return provider.id_value.clone()}
pub fn (provider &Provider) name() string{return provider.name_value.clone()}
pub fn (provider &Provider) icon() IconOrSvg{return provider.icon_value.clone()}
pub fn (provider &Provider) default_model(cx u64) ?LanguageModel{return provider.default_model_fn(&provider.client.owner,cx)}
pub fn (provider &Provider) default_fast_model(cx u64) ?LanguageModel{return provider.default_fast_model_fn(&provider.client.owner,cx)}
pub fn (provider &Provider) provided_models(cx u64) []LanguageModel{return provider.models_fn(&provider.client.owner,cx)}
pub fn (provider &Provider) recommended_models(cx u64) []LanguageModel{return provider.recommended_fn(&provider.client.owner,cx)}
pub fn (provider &Provider) is_authenticated(cx u64) bool{return provider.authenticated_fn(&provider.client.owner,cx)}
pub fn (provider &Provider) authenticate(cx u64) !{provider.authenticate_fn(&provider.client.owner,cx)!}
pub fn (provider &Provider) refresh_models(cx u64){provider.refresh_fn(&provider.client.owner,cx)}
pub fn (provider &Provider) settings_view(cx u64) ?ProviderSettingsView{return provider.settings_fn(&provider.client.owner,cx)}
pub fn (provider &Provider) set_api_key(key ?string,cx u64) !{provider.set_key_fn(&provider.client.owner,key,cx)!}
pub fn (provider &Provider) authentication_error_message() string{return 'The API key for ${provider.name_value} is invalid or has expired. Update your key in Settings > AI > LLM Providers to continue.'}
pub fn (provider &Provider) missing_credentials_error_message() string{return 'No API key is configured for ${provider.name_value}. Add your key in Settings > AI > LLM Providers to continue.'}
pub fn (provider &Provider) fast_mode_confirmation(cx u64) ?FastModeConfirmation{return provider.fast_confirmation_fn(&provider.client.owner,cx)}

pub struct ProviderState implements Owned {
pub:
 owner Handle @[required]
 entity_fn fn (&Handle) ?Handle @[required]
 observe_fn fn (Handle,Handle,fn (&Handle)) Handle @[required]
}
pub fn (state &ProviderState) observable_entity() ?Handle{return state.entity_fn(&state.owner)}
pub fn (state &ProviderState) subscribe(callback_owner Handle,callback fn (&Handle)) ?Handle {
 entity:=state.observable_entity() or{return none}
 return state.observe_fn(entity,callback_owner,callback)
}
pub fn init(cx u64,registry_init fn (u64)){registry_init(cx)}
