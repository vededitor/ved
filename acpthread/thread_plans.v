// Translation of crates/acp_thread/src/acp_thread.rs:7354-7518.
module acpthread

pub fn (self &AcpThread) plan() ?Plan {
	key := self.visible_plan or { return none }
	if plan := self.plans[key] { return plan.clone() }
	return none
}

pub fn (self &AcpThread) plan_by_id(id string) ?Plan {
	key := PlanIdentity{ kind: .keyed, id: id }.key()
	if plan := self.plans[key] { return plan.clone() }
	return none
}

pub fn (mut self AcpThread) update_plan(request AcpPlan, mut cx App) ! {
	mut entries := []AcpPlanEntry{cap: request.entries.len}
	for entry in request.entries { entries << plan_entry_from_v1(entry.clone())! }
	self.replace_plan(PlanIdentity{ kind: .legacy }, PlanContentUpdate{ kind: .items, entries: entries }, request.meta, none, mut cx)
}

pub fn (mut self AcpThread) apply_v1_plan_update(update AcpPlanUpdate, mut cx App) ! {
	match update.kind {
		.items {
			mut entries := []AcpPlanEntry{cap: update.items.entries.len}
			for entry in update.items.entries { entries << plan_entry_from_v1(entry.clone())! }
			self.upsert_plan_items(AcpPlanItems{ plan_id: plan_id_from_v1(update.items.plan_id.clone()), entries: entries, meta: update.items.meta }, update.meta, mut cx)
		}
		.markdown {
			self.upsert_plan_markdown(AcpPlanMarkdown{ plan_id: plan_id_from_v1(update.markdown.plan_id.clone()), content: update.markdown.content.clone(), path: update.markdown.path, meta: update.markdown.meta }, update.meta, mut cx)
		}
		.other { return error('unsupported plan update content: ${update.other.json_str()}') }
	}
}

pub fn (mut self AcpThread) upsert_plan_items(plan AcpPlanItems, update_meta ?Metadata, mut cx App) {
	self.replace_plan(PlanIdentity{ kind: .keyed, id: plan.plan_id.clone() }, PlanContentUpdate{ kind: .items, entries: plan.entries.clone() }, plan.meta, update_meta, mut cx)
}

pub fn (mut self AcpThread) upsert_plan_markdown(plan AcpPlanMarkdown, update_meta ?Metadata, mut cx App) {
	path_style := self.project.path_style
	// ACP requires an absolute path. Like a malformed one, a relative path means the
	// plan has no file.
	mut path := ?string(none)
	if candidate := plan.path {
		if path_style.is_absolute(candidate.clone()) {
			path = candidate.clone()
		} else {
			cx.log_error('Ignoring relative plan file path ${candidate}')
		}
	}
	self.replace_plan(PlanIdentity{ kind: .keyed, id: plan.plan_id.clone() }, PlanContentUpdate{ kind: .markdown, content: plan.content.clone(), path: path }, plan.meta, update_meta, mut cx)
}

pub fn (mut self AcpThread) remove_plan(plan_id string, mut cx App) {
	identity := PlanIdentity{ kind: .keyed, id: plan_id }
	key := identity.key()
	if key !in self.plans { return }
	self.plans.delete(key)
	self.fall_back_from_visible_plan(&identity, &cx)
	cx.notify()
}

// A user dismissal (no visible plan) stays in effect; only an agent removing or emptying
// the plan on screen moves the panel to the next most recently changed plan. Empty plans
// are skipped because the panel hides them, which would mask a non-empty one.
pub fn (mut self AcpThread) fall_back_from_visible_plan(identity &PlanIdentity, cx &App) {
	if visible := self.visible_plan {
		if visible != identity.key() { return }
		mut latest := u64(0)
		mut selected := ?string(none)
		for key, plan in self.plans {
			if !plan.is_empty(cx) && (selected == none || plan.last_changed >= latest) {
				latest = plan.last_changed
				selected = key.clone()
			}
		}
		self.visible_plan = selected
	}
}

pub fn (mut self AcpThread) replace_plan(identity PlanIdentity, update PlanContentUpdate, meta ?Metadata, update_meta ?Metadata, mut cx App) {
	key := identity.key()
	is_new := key !in self.plans
	mut plan := Plan{}
	if previous := self.plans[key] { plan = previous.clone() }
	changed := plan.replace(update, meta, update_meta, mut cx)
	if is_new || changed || identity.kind == .legacy {
		self.plan_change_count++
		plan.last_changed = self.plan_change_count
		is_empty := plan.is_empty(&cx)
		self.plans[key.clone()] = plan
		if is_empty {
			self.fall_back_from_visible_plan(&identity, &cx)
		} else {
			self.visible_plan = key.clone()
		}
	} else {
		self.plans[key.clone()] = plan
	}
	cx.notify()
}

pub fn (mut self AcpThread) clear_completed_plan_entries(mut cx App) {
	// V1's next-turn cleanup is a compatibility policy, not authority to alter keyed plans.
	identity := PlanIdentity{ kind: .legacy }
	key := identity.key()
	if previous := self.plans[key] {
		if previous.content.kind == .items {
			mut plan := previous.clone()
			mut remaining := []PlanEntry{}
			for entry in plan.content.items {
				if entry.source.status != .completed { remaining << entry.clone() }
			}
			plan.content.items = remaining
			is_empty := plan.content.items.len == 0
			self.plans[key.clone()] = plan
			if is_empty { self.fall_back_from_visible_plan(&identity, &cx) }
		}
	}
	cx.notify()
}

pub fn (mut self AcpThread) clear_plan(mut cx App) {
	self.visible_plan = none
	cx.notify()
}
