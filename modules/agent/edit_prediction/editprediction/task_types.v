// SPDX-License-Identifier: GPL-3.0-or-later
module editprediction

import modules.text.bufferdiff as text

pub struct RequestContinuation implements Owned, IClone {
pub mut:
	task          []SharedTask
	completed     bool
	result        []PredictionResult
	error_message string
}

pub struct DetachedPrediction implements Owned, IClone {
pub mut:
	project_id u64
	pending    PendingPrediction
}

pub struct Rejection implements IClone {
pub:
	request_id    string
	reason        RejectReason
	was_shown     bool
	model_version OptionalString
	e2e_latency   ?Duration
}

pub struct RejectionPayload implements IClone {
pub:
	rejection       Rejection
	organization_id OptionalString
}

pub struct RejectionWorker implements Owned, IClone {
pub mut:
	client                  NativeOwners
	token                   NativeOwners
	app_version             string
	incoming                []RejectionPayload
	batch                   []Rejection
	closed                  bool
	finished                bool
	wake_at                 ?u64
	triggering_organization OptionalString
	in_flight               []HttpTask
	flush_start             int
	channel                 NativeOwners
}

pub struct ReadyCapture implements IClone {
pub:
	capture      PendingPredictionCapture
	settled_text string
}

pub struct SettlementGroup implements IClone {
pub:
	organization_id OptionalString
pub mut:
	captures []ReadyCapture
}

pub struct SettlementSample implements IClone {
pub:
	context                       CapturedContext
	editable_path                 string
	editable_offset_range         text.ByteRange
	next_edit_cursor_offset       ?u64
	future_edit_history_events    []SharedEvent
	navigation_history            []RecentFile
	edit_events_before_quiescence u64
}

pub struct SettledPrediction implements IClone {
pub:
	request_id              string
	settled_editable_region OptionalString
	ts_error_count_before   u64
	ts_error_count_after    u64
	can_collect_data        bool
	is_in_open_source_repo  bool
	sample                  []SettlementSample
	kept                    KeptRate
	model_version           OptionalString
	e2e_latency_ms          u64
}

pub struct SettlementBatchTask implements Owned, IClone {
pub mut:
	client         NativeOwners
	token          NativeOwners
	app_version    string
	groups         []SettlementGroup
	group_index    int
	chunk_index    int
	item_index     int
	records        []SettledPrediction
	current_metric []KeptRate
	http           []HttpTask
	finished       bool
	url            string
}

pub struct SettlementWorker implements Owned, IClone {
pub mut:
	client      NativeOwners
	token       NativeOwners
	app_version string
	incoming    []u64
	closed      bool
	finished    bool
	next_wake   ?u64
	batches     []SettlementBatchTask
	channel     NativeOwners
	store       []WeakHandle
}
