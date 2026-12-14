// SPDX-License-Identifier: GPL-3.0-or-later
// Port of crates/cloud_api_types/src/cloud_api_types.rs.
module cloudapitypes

import json2
import sync.arc
import modules.network.cloudtimestamp
import modules.agent.edit_prediction.zetaprompt

// The missing extension, internal_api, known_or_unknown, plan, and
// websocket_protocol siblings still need typed wire codecs. Timestamp and
// zeta prompt values reuse the translated sibling types.
pub const zed_system_id_header_name = 'x-zed-system-id'
pub const max_edit_prediction_settled_per_request = 32

// The original Rust wrappers serialize as strings. OrganizationId retains
// the shared immutable allocation and supplies an explicit wire accessor.
pub struct OrganizationId implements IClone {
pub:
    value arc.Arc[string]
}
pub fn organization_id(value string) OrganizationId { return OrganizationId{arc.new(value)} }
pub fn (id &OrganizationId) clone() OrganizationId { return OrganizationId{id.value.clone()} }
pub fn (id &'a OrganizationId) as_str['a]() &'a string { return id.value.get() }

pub struct LlmToken implements IClone {
pub:
    value string
}

// String-keyed maps preserve the JSON object representation of OrganizationId.
// Plan wire values are explicit JSON placeholders pending the plan sibling.

pub struct GetAuthenticatedUserResponse {
pub:
    user AuthenticatedUser
    feature_flags []string
    // Rust wire attribute: #[serde(default)]
    organizations []Organization
    // Rust wire attribute: #[serde(default)]
    default_organization_id ?OrganizationId
    // Rust wire attribute: #[serde(default)]
    plans_by_organization map[string]json2.Any
    // Rust wire attribute: #[serde(default)]
    configuration_by_organization map[string]OrganizationConfiguration
    plan json2.Any
}

pub struct AuthenticatedUser {
pub:
    id_v2 string
    legacy_user_id i32
    metrics_id string
    username string
    avatar_url string
    github_login string
    name ?string
    is_staff bool
    accepted_tos_at ?cloudtimestamp.Timestamp
    has_connected_to_collab_once bool
}

pub struct Organization {
pub:
    id OrganizationId
    name arc.Arc[string]
    is_personal bool
    // Rust wire attribute: #[serde(default)]
    ui_permissions OrganizationUiPermissions
}

pub struct OrganizationUiPermissions {
pub:
    // Rust wire attribute: #[serde(default)]
    can_install_github_app bool
    /// Whether the user is an owner or admin, who may update the organization.
    ///
    /// This is also true for the owner of a personal organization.
    // Rust wire attribute: #[serde(default)]
    can_manage_organization bool
}

pub struct OrganizationConfiguration {
pub:
    is_zed_model_provider_enabled bool
    is_agent_thread_feedback_enabled bool
    is_collaboration_enabled bool
    edit_prediction OrganizationEditPredictionConfiguration
}

pub struct OrganizationEditPredictionConfiguration {
pub:
    is_enabled bool
    is_feedback_enabled bool
}

pub struct CreateLlmTokenBody {
pub:
    organization_id OrganizationId
}

pub struct CreateLlmTokenResponse {
pub:
    token LlmToken
}

pub struct UpdateSystemSettingsBody {
pub:
    selected_organization_id ?OrganizationId
}

pub struct SystemSettings {
pub:
    selected_organization_id ?OrganizationId
}

pub struct SubmitAgentThreadFeedbackBody {
pub:
    organization_id OrganizationId
    agent string
    session_id string
    parent_session_id ?string
    rating string
    thread json2.Any
}

pub struct SubmitAgentThreadFeedbackCommentsBody {
pub:
    organization_id OrganizationId
    agent string
    session_id string
    comments string
    thread json2.Any
}

pub struct SubmitEditPredictionFeedbackBody {
pub:
    organization_id OrganizationId
    request_id string
    rating string
    inputs json2.Any
    output ?string
    // Rust wire attribute: #[serde(skip_serializing_if = "Option::is_none")]
    expected_output ?string
    feedback string
}

pub struct SettledEditPrediction {
pub:
    request_id string
    // Rust wire attribute: #[serde(skip_serializing_if = "Option::is_none")]
    settled_editable_region ?string
    ts_error_count_before_prediction int
    ts_error_count_after_prediction int
    can_collect_data bool
    is_in_open_source_repo bool
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Option::is_none")]
    sample_data ?SettledEditPredictionSampleData
    // Rust wire attribute: #[serde(flatten)]
    kept_chars EditPredictionSettledKeptChars
    example ?json2.Any
    model_version ?string
    e2e_latency_ms u64 @[json: 'e2e_latency']
}

pub struct SettledEditPredictionSampleData {
pub:
    repository_url ?string
    revision ?string
    /// Note: this is only the uncommitted diff for files in `edit_history`
    /// This is done to avoid excessive memory usage
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Option::is_none")]
    uncommitted_diff ?string
    editable_path arc.Arc[string]
    editable_offset_range zetaprompt.ByteRange
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Vec::is_empty")]
    buffer_diagnostics []zetaprompt.ActiveBufferDiagnostic
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Vec::is_empty")]
    editable_context []zetaprompt.RelatedFile
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Vec::is_empty")]
    future_edit_history_events []arc.Arc[zetaprompt.Event]
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Vec::is_empty")]
    navigation_history []EditPredictionRecentFile
    edit_events_before_quiescence u32
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Option::is_none")]
    next_edit_cursor_offset ?int
}

pub struct SubmitEditPredictionSettledBatchBody {
pub:
    predictions []SettledEditPrediction
}

pub struct SubmitEditPredictionSettledResponse {
pub:
    path arc.Arc[string]
    // Rust wire attribute: #[serde(default, skip_serializing_if = "Option::is_none")]
    cursor_position ?int
}

pub struct EditPredictionSettledKeptChars {
pub:
    candidate_new int @[json: 'edit_bytes_candidate_new']
    reference_new int @[json: 'edit_bytes_reference_new']
    candidate_deleted int @[json: 'edit_bytes_candidate_deleted']
    reference_deleted int @[json: 'edit_bytes_reference_deleted']
    kept int @[json: 'edit_bytes_kept']
    correctly_deleted int @[json: 'edit_bytes_correctly_deleted']
    discarded int @[json: 'edit_bytes_discarded']
    context int @[json: 'edit_bytes_context']
    kept_rate f64 @[json: 'edit_bytes_kept_rate']
    recall_rate f64 @[json: 'edit_bytes_recall_rate']
}

pub struct SubmitEditPredictionSettledResponse {}
