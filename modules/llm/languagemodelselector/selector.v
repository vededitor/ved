// SPDX-License-Identifier: GPL-3.0-or-later
module languagemodelselector

import sync.arc
import modules.search.fuzzymatcher

$if !ownership ? {
	$compile_error('languagemodelselector requires V -ownership')
}

pub enum IconKind {
	icon
	svg
}

pub struct IconOrSvg implements Owned, IClone {
pub:
	kind  IconKind
	value string
}

pub struct LanguageModel implements Owned, IClone {
pub:
	id             string
	name           string
	provider_id    string
	provider_name  string
	is_latest      bool
	cost_info      ?string
	native_payload []u8
}

pub fn (model &LanguageModel) is_same_as(other &LanguageModel) bool {
	return model.id == other.id && model.provider_id == other.provider_id
}

pub struct Favorite implements Owned, IClone {
pub:
	provider_id string
	model_id    string
}

pub struct Provider implements Owned, IClone {
pub:
	id            string
	name          string
	icon          IconOrSvg
	visible       bool = true
	authenticated bool
	models        []LanguageModel
	recommended   []LanguageModel
}

pub struct ModelInfo implements Owned, IClone {
pub:
	model       LanguageModel
	icon        IconOrSvg
	is_favorite bool
}

pub fn new_model_info(provider &Provider, model LanguageModel, favorites &[]Favorite) ModelInfo {
	mut favorite := false
	for i in 0 .. favorites.len {
		if favorites[i].provider_id == provider.id && favorites[i].model_id == model.id {
			favorite = true
			break
		}
	}
	return ModelInfo{ model: model, icon: provider.icon.clone(), is_favorite: favorite }
}

pub struct ProviderModels implements Owned {
pub:
	provider_id string
pub mut:
	models []ModelInfo
}

pub struct GroupedModels implements Owned {
pub:
	favorites   []ModelInfo
	recommended []ModelInfo
	all         []ProviderModels
}

pub fn new_grouped_models(all []ModelInfo, recommended []ModelInfo) GroupedModels {
	mut favorites := []ModelInfo{}
	mut grouped := []ProviderModels{}
	for i in 0 .. all.len {
		if all[i].is_favorite { favorites << all[i].clone() }
		provider := all[i].model.provider_id.clone()
		mut found := -1
		for j in 0 .. grouped.len {
			if grouped[j].provider_id == provider {
				found = j
				break
			}
		}
		if found >= 0 {
			grouped[found].models << all[i].clone()
		} else {
			grouped << ProviderModels{ provider_id: provider.clone(), models: [all[i].clone()] }
		}
	}
	drop_owned(all)
	return GroupedModels{ favorites: favorites, recommended: recommended, all: grouped }
}

pub enum EntryKind {
	model
	separator
}

pub struct LanguageModelPickerEntry implements Owned, IClone {
pub:
	kind  EntryKind
	model ?ModelInfo
	title string
}

pub fn (models &GroupedModels) entries() []LanguageModelPickerEntry {
	return grouped_entries(models)
}

fn grouped_entries(models &GroupedModels) []LanguageModelPickerEntry {
	mut result_entries := []LanguageModelPickerEntry{}
	if models.favorites.len > 0 {
		result_entries << LanguageModelPickerEntry{ kind: .separator, title: 'Favorite' }
		for i in 0 .. models.favorites.len {
			result_entries << LanguageModelPickerEntry{ model: models.favorites[i].clone() }
		}
	}
	if models.recommended.len > 0 {
		result_entries << LanguageModelPickerEntry{ kind: .separator, title: 'Recommended' }
		for i in 0 .. models.recommended.len {
			result_entries << LanguageModelPickerEntry{ model: models.recommended[i].clone() }
		}
	}
	for i in 0 .. models.all.len {
		group := &models.all[i]
		if group.models.len > 0 {
			result_entries << LanguageModelPickerEntry{ kind: .separator, title: group.models[0].model.provider_name.clone() }
			for j in 0 .. group.models.len {
				result_entries << LanguageModelPickerEntry{ model: group.models[j].clone() }
			}
		}
	}
	finished := result_entries.clone()
	drop_owned(result_entries)
	return finished
}

pub fn all_models(runtime &Runtime) GroupedModels {
	mut recommended := []ModelInfo{}
	mut models := []ModelInfo{}
	for i in 0 .. runtime.providers.len {
		provider := &runtime.providers[i]
		if !provider.visible { continue }
		for j in 0 .. provider.recommended.len {
			recommended << new_model_info(provider, provider.recommended[j].clone(), &runtime.favorites)
		}
		for j in 0 .. provider.models.len {
			models << new_model_info(provider, provider.models[j].clone(), &runtime.favorites)
		}
	}
	return new_grouped_models(models, recommended)
}

pub struct ModelMatcher implements Owned {
	models     []ModelInfo
	candidates []fuzzymatcher.StringCandidate
}

pub fn new_matcher(models []ModelInfo) ModelMatcher {
	candidates := make_match_candidates(&models)
	return ModelMatcher{ models: models, candidates: candidates }
}

pub fn make_match_candidates(models &[]ModelInfo) []fuzzymatcher.StringCandidate {
	mut candidates := []fuzzymatcher.StringCandidate{}
	for i in 0 .. models.len {
		candidates << fuzzymatcher.string_candidate(i, models[i].model.provider_name + '/' + models[i].model.name)
	}
	return candidates
}

struct FuzzyMatch implements Copy {
	id    int
	score f64
}

fn build_match(candidate &fuzzymatcher.StringCandidate, score f64, _ &[]int) FuzzyMatch {
	return FuzzyMatch{ id: candidate.id, score: score }
}

pub fn (matcher &ModelMatcher) fuzzy_search(query &string) []ModelInfo {
	return fuzzy_search_models(matcher, query)
}

fn fuzzy_search_models(matcher &ModelMatcher, query &string) []ModelInfo {
	mut found := []FuzzyMatch{}
	if query.len == 0 {
		for i in 0 .. matcher.models.len { found << FuzzyMatch{ id: i } }
	} else {
		mut engine := fuzzymatcher.from_query(query, false, true)
		cancel := arc.new_atomic(false)
		engine.match_candidates[fuzzymatcher.StringCandidate, FuzzyMatch](&[]rune{}, &[]rune{}, &matcher.candidates, mut found, &cancel, build_match)
	}
	if query.len > 0 {
		// The external match_strings cap ranks equal scores by descending ID.
		found.sort_with_compare(fn (a &FuzzyMatch, b &FuzzyMatch) int {
			if a.score > b.score { return -1 }
			if a.score < b.score { return 1 }
			return if a.id > b.id {
				-1
			} else if a.id < b.id {
				1
			} else {
				0
			}
		})
	}
	limit := if found.len > 100 { 100 } else { found.len }
	mut selected := []FuzzyMatch{}
	for i in 0 .. limit { selected << FuzzyMatch{ id: found[i].id, score: found[i].score } }
	// The selector then reorders the retained matches by ascending candidate ID.
	selected.sort_with_compare(fn (a &FuzzyMatch, b &FuzzyMatch) int {
		if a.score > b.score { return -1 }
		if a.score < b.score { return 1 }
		return if a.id < b.id {
			-1
		} else if a.id > b.id {
			1
		} else {
			0
		}
	})
	mut result := []ModelInfo{}
	for i in 0 .. selected.len { result << matcher.models[selected[i].id].clone() }
	drop_owned(selected)
	drop_owned(found)
	return result
}

pub fn (matcher &ModelMatcher) exact_search(query &string) []ModelInfo {
	return exact_search_models(matcher, query)
}

fn exact_search_models(matcher &ModelMatcher, query &string) []ModelInfo {
	needle := unicode_lower(query)
	mut result := []ModelInfo{}
	for i in 0 .. matcher.models.len {
		lower := unicode_lower(&matcher.models[i].model.name)
		if lower.contains(needle) { result << matcher.models[i].clone() }
	}
	return result
}

fn unicode_lower(text &string) string { return unicode_lowercase(text.clone()) }

pub struct PickerToken {
pub:
	id u64
}

pub struct FocusToken {
pub:
	id u64
}

pub struct Subscription implements Owned, Drop {
pub:
	id      u64
	release fn (u64) = no_release
}

fn no_release(_ u64) {}

pub fn (mut subscription Subscription) drop() { subscription.release(subscription.id) }

pub struct GetActiveModel implements Owned, Drop {
pub:
	id      u64
	call    fn (u64, &Runtime) ?LanguageModel = default_active
	release fn (u64) = no_release
}

pub struct OnModelChanged implements Owned, Drop {
pub:
	id      u64
	call    fn (u64, LanguageModel, mut Runtime) = default_changed
	release fn (u64) = no_release
}

pub struct OnToggleFavorite implements Owned, Drop {
pub:
	id      u64
	call    fn (u64, LanguageModel, bool, mut Runtime) = default_toggle_favorite
	release fn (u64) = no_release
}

pub fn (mut callback GetActiveModel) drop() { callback.release(callback.id) }

pub fn (mut callback OnModelChanged) drop() { callback.release(callback.id) }

pub fn (mut callback OnToggleFavorite) drop() { callback.release(callback.id) }

fn default_active(_ u64, runtime &Runtime) ?LanguageModel {
	if runtime.active_model != none { return runtime.active_model.clone() }
	return none
}

fn default_changed(_ u64, model LanguageModel, mut runtime Runtime) {
	runtime.changed_models << model.clone()
	runtime.active_model = model
}

pub struct FavoriteToggle implements Owned {
pub:
	model    LanguageModel
	favorite bool
}

fn default_toggle_favorite(_ u64, model LanguageModel, favorite bool, mut runtime Runtime) {
	runtime.favorite_toggles << FavoriteToggle{ model: model, favorite: favorite }
}

pub enum RegistryEvent {
	provider_state_changed
	added_provider
	removed_provider
	other
}

pub struct RegistryBinding implements Owned {
	owner arc.Weak[PickerToken]
	lease arc.Weak[Subscription]
}

pub struct Runtime {
pub:
	release_subscription fn (u64) = no_release
pub mut:
	providers            []Provider
	favorites            []Favorite
	active_model         ?LanguageModel
	changed_models       []LanguageModel
	favorite_toggles     []FavoriteToggle
	bindings             []RegistryBinding
	pending_matches      []MatchTask
	notifications        int
	dismiss_events       []u64
	refreshes            int
	menu_toggles         int
	settings_actions     []u64
	next_subscription_id u64 = 1
}

pub struct LanguageModelPickerDelegate implements Owned {
	owner              arc.Weak[PickerToken]
	on_model_changed   arc.Arc[OnModelChanged]
	get_active_model   arc.Arc[GetActiveModel]
	on_toggle_favorite arc.Arc[OnToggleFavorite]
mut:
	all_models    arc.Arc[GroupedModels]
	subscriptions []arc.Arc[Subscription]
	focus         arc.Arc[FocusToken]
pub:
	popover_styles bool
pub mut:
	filtered_entries     []LanguageModelPickerEntry
	selected_index_value int
}

pub fn new_delegate(get_active arc.Arc[GetActiveModel], changed arc.Arc[OnModelChanged], favorite arc.Arc[OnToggleFavorite], popover bool, focus arc.Arc[FocusToken], owner &arc.Arc[PickerToken], mut runtime Runtime) LanguageModelPickerDelegate {
	models := all_models(&runtime)
	entries := models.entries()
	active := get_active.get().call(get_active.get().id, &runtime)
	selected := get_active_model_index(&entries, active)
	lease := arc.new(Subscription{ id: runtime.next_subscription_id, release: runtime.release_subscription })
	runtime.next_subscription_id++
	runtime.bindings << RegistryBinding{ owner: owner.downgrade(), lease: lease.downgrade() }
	return LanguageModelPickerDelegate{
		owner:                owner.downgrade()
		on_model_changed:     changed
		get_active_model:     get_active
		on_toggle_favorite:   favorite
		all_models:           arc.new(models)
		filtered_entries:     entries
		selected_index_value: selected
		subscriptions:        [lease]
		popover_styles:       popover
		focus:                focus
	}
}

pub fn get_active_model_index(entries &[]LanguageModelPickerEntry, active ?LanguageModel) int {
	if model := active { return find_active(entries, model) }
	return 0
}

fn find_active(entries &[]LanguageModelPickerEntry, active LanguageModel) int {
	mut found := 0
	for i in 0 .. entries.len {
		if entries[i].kind == .model && entries[i].model != none {
			if entries[i].model.model.is_same_as(&active) {
				found = i
				break
			}
		}
	}
	drop_owned(active)
	return found
}

pub fn (delegate &LanguageModelPickerDelegate) active_model(runtime &Runtime) ?LanguageModel {
	return delegate.get_active_model.get().call(delegate.get_active_model.get().id, runtime)
}

pub fn (delegate &LanguageModelPickerDelegate) favorites_count() int {
	return delegate.all_models.get().favorites.len
}

fn active_favorite(models &GroupedModels, active ?LanguageModel) int {
	if model := active { return find_favorite(models, model) }
	return -1
}

fn find_favorite(models &GroupedModels, active LanguageModel) int {
	mut found := -1
	for i in 0 .. models.favorites.len {
		if models.favorites[i].model.provider_id == active.provider_id && models.favorites[i].model.id == active.id {
			found = i
			break
		}
	}
	drop_owned(active)
	return found
}

pub fn (mut delegate LanguageModelPickerDelegate) cycle_favorite_models(mut runtime Runtime) {
	models := delegate.all_models.get()
	if models.favorites.len == 0 { return }
	current := active_favorite(models, delegate.active_model(&runtime))
	next := if current < 0 { 0 } else { (current + 1) % models.favorites.len }
	model := models.favorites[next].model.clone()
	delegate.on_model_changed.get().call(delegate.on_model_changed.get().id, model, mut runtime)
	// Align the picker selection with the newly-active model
	index := get_active_model_index(&delegate.filtered_entries, delegate.active_model(&runtime))
	delegate.set_selected_index(index, mut runtime)
}

pub fn name() string { return 'language model selector' }

pub fn (delegate &LanguageModelPickerDelegate) match_count() int {
	return delegate.filtered_entries.len
}

pub fn (delegate &LanguageModelPickerDelegate) selected_index() int {
	return delegate.selected_index_value
}

pub fn (mut delegate LanguageModelPickerDelegate) set_selected_index(index int, mut runtime Runtime) {
	last := if delegate.filtered_entries.len > 0 { delegate.filtered_entries.len - 1 } else { 0 }
	delegate.selected_index_value = if index < last { index } else { last }
	runtime.notifications++
}

pub fn (delegate &LanguageModelPickerDelegate) can_select(index int) bool {
	return index >= 0 && index < delegate.filtered_entries.len && delegate.filtered_entries[index].kind == .model
}

pub fn (delegate &LanguageModelPickerDelegate) placeholder_text() string {
	return 'Select a model…'
}

pub struct MatchTask implements Owned {
	owner     arc.Weak[PickerToken]
	cancelled arc.Atomic[bool]
	filtered  GroupedModels
	active    ?LanguageModel
}

pub struct MatchHandle implements Owned, Drop {
mut:
	cancelled arc.Atomic[bool]
}

pub fn (mut handle MatchHandle) drop() {
	handle.cancelled.store(true)
	handle.cancelled.drop()
}

pub fn (delegate &LanguageModelPickerDelegate) update_matches(query string, runtime &Runtime) MatchTask {
	return new_match_task(delegate, query, runtime)
}

fn new_match_task(delegate &LanguageModelPickerDelegate, query string, runtime &Runtime) MatchTask {
	active := delegate.active_model(runtime)
	mut configured := []string{}
	for i in 0 .. runtime.providers.len {
		provider := &runtime.providers[i]
		if provider.visible && provider.authenticated && provider.id !in configured {
			configured << provider.id.clone()
		}
	}
	models := delegate.all_models.get()
	mut recommended := []ModelInfo{}
	mut available := []ModelInfo{}
	for i in 0 .. models.recommended.len {
		if models.recommended[i].model.provider_id in configured {
			recommended << models.recommended[i].clone()
		}
	}
	for i in 0 .. models.all.len {
		for j in 0 .. models.all[i].models.len {
			if models.all[i].models[j].model.provider_id in configured {
				available << models.all[i].models[j].clone()
			}
		}
	}
	recommended_matcher := new_matcher(recommended)
	all_matcher := new_matcher(available)
	exact := recommended_matcher.exact_search(&query)
	fuzzy := all_matcher.fuzzy_search(&query)
	return MatchTask{ owner: delegate.owner.clone(), cancelled: arc.new_atomic(false), filtered: new_grouped_models(fuzzy, exact), active: active }
}

pub struct LanguageModelPicker implements Owned {
	owner arc.Arc[PickerToken]
mut:
	pending_handle ?MatchHandle
pub:
	popover            bool
	embedded           bool
	show_scrollbar     bool = true
	initial_width_rems ?f32
pub mut:
	delegate LanguageModelPickerDelegate
	query    string
}

pub fn language_model_picker(get_active arc.Arc[GetActiveModel], changed arc.Arc[OnModelChanged], favorite arc.Arc[OnToggleFavorite], popover bool, focus arc.Arc[FocusToken], owner arc.Arc[PickerToken], mut runtime Runtime) LanguageModelPicker {
	delegate := new_delegate(get_active, changed, favorite, popover, focus, &owner, mut runtime)
	return LanguageModelPicker{
		owner:              owner
		delegate:           delegate
		popover:            popover
		embedded:           !popover
		initial_width_rems: if popover {
			?f32(20)
		} else {
			none
		}
	}
}

pub fn (mut picker LanguageModelPicker) update_query(query string, mut runtime Runtime) {
	task := picker.delegate.update_matches(query.clone(), &runtime)
	picker.query = query
	picker.pending_handle = MatchHandle{ cancelled: task.cancelled.clone() }
	runtime.pending_matches << task
}

pub fn (task MatchTask) complete(mut picker LanguageModelPicker, mut runtime Runtime) bool {
	result := complete_matches(&task, mut picker, mut runtime)
	drop_owned(task)
	return result
}

fn clone_task_active(task &MatchTask) ?LanguageModel {
	if task.active != none { return task.active.clone() }
	return none
}

fn picker_matches(owner arc.Arc[PickerToken], expected &arc.Arc[PickerToken]) bool {
	return arc.ptr_eq(&owner, expected)
}

fn complete_matches(task &MatchTask, mut picker LanguageModelPicker, mut runtime Runtime) bool {
	if task.cancelled.load() { return false }
	owner := task.owner.upgrade() or { return false }
	if !picker_matches(owner, &picker.owner) { return false }
	picker.delegate.filtered_entries = task.filtered.entries()
	// Finds the currently selected model in the list
	index := get_active_model_index(&picker.delegate.filtered_entries, clone_task_active(task))
	mut selectable := index
	for selectable < picker.delegate.filtered_entries.len && !picker.delegate.can_select(selectable) {
		selectable++
	}
	if selectable >= picker.delegate.filtered_entries.len { selectable = index }
	picker.delegate.set_selected_index(selectable, mut runtime)
	runtime.notifications++
	return true
}

fn subscription_alive(lease arc.Arc[Subscription]) bool { return lease.get().id > 0 }

pub fn (binding &RegistryBinding) dispatch(event RegistryEvent, mut picker LanguageModelPicker, mut runtime Runtime) bool {
	lease := binding.lease.upgrade() or { return false }
	if !subscription_alive(lease) { return false }
	owner := binding.owner.upgrade() or { return false }
	if !picker_matches(owner, &picker.owner) { return false }
	if event in [.provider_state_changed, .added_provider, .removed_provider] {
		picker.delegate.all_models = arc.new(all_models(&runtime))
		// Update matches will automatically drop the previous task
		// if we get a provider event again
		picker.update_query(picker.query.clone(), mut runtime)
	}
	return true
}

pub fn (delegate &LanguageModelPickerDelegate) model_at(index int) ?LanguageModel {
	if !delegate.can_select(index) { return none }
	if delegate.filtered_entries[index].model != none {
		return delegate.filtered_entries[index].model.model.clone()
	}
	return none
}

pub fn (mut delegate LanguageModelPickerDelegate) confirm(secondary bool, mut runtime Runtime) {
	_ = secondary
	model := delegate.model_at(delegate.selected_index_value) or { return }
	delegate.on_model_changed.get().call(delegate.on_model_changed.get().id, model, mut runtime)
	delegate.set_selected_index(delegate.selected_index_value, mut runtime)
	delegate.dismissed(mut runtime)
}

pub fn (delegate &LanguageModelPickerDelegate) dismissed(mut runtime Runtime) {
	if owner := delegate.owner.upgrade() { emit_dismiss(owner, mut runtime) }
}

fn emit_dismiss(owner arc.Arc[PickerToken], mut runtime Runtime) {
	runtime.dismiss_events << owner.get().id
}

pub enum MatchViewKind {
	header
	model
}

pub struct MatchView implements Owned {
	owner    arc.Weak[PickerToken]
	callback ?arc.Arc[OnToggleFavorite]
	model    ?LanguageModel
pub:
	kind        MatchViewKind
	index       int
	title       string
	separated   bool
	icon        ?IconOrSvg
	is_selected bool
	is_focused  bool
	is_latest   bool
	is_favorite bool
	cost_info   ?string
}

fn model_is_active(model &LanguageModel, active ?LanguageModel) bool {
	if current := active { return active_equal(current, model) }
	return false
}

fn active_equal(active LanguageModel, model &LanguageModel) bool {
	result := active.provider_id == model.provider_id && active.id == model.id
	drop_owned(active)
	return result
}

fn cloned_cost(model &LanguageModel) ?string {
	if model.cost_info != none { return model.cost_info.clone() }
	return none
}

pub fn (delegate &LanguageModelPickerDelegate) render_match(index int, selected bool, runtime &Runtime) ?MatchView {
	if index < 0 || index >= delegate.filtered_entries.len { return none }
	entry := &delegate.filtered_entries[index]
	if entry.kind == .separator {
		return MatchView{ owner: delegate.owner.clone(), kind: .header, index: index, title: entry.title.clone(), separated: index > 1 }
	}
	if entry.model == none { return none }
	return render_model(entry.model.clone(), index, selected, delegate.active_model(runtime), delegate.on_toggle_favorite.clone(), delegate.owner.clone())
}

fn render_model(info ModelInfo, index int, selected bool, active ?LanguageModel, callback arc.Arc[OnToggleFavorite], owner arc.Weak[PickerToken]) MatchView {
	view := MatchView{
		owner:       owner
		callback:    callback
		model:       info.model.clone()
		kind:        .model
		index:       index
		title:       info.model.name.clone()
		icon:        info.icon.clone()
		is_selected: model_is_active(&info.model, active)
		is_focused:  selected
		is_latest:   info.model.is_latest
		is_favorite: info.is_favorite
		cost_info:   cloned_cost(&info.model)
	}
	drop_owned(info)
	return view
}

fn view_model(view &MatchView) ?LanguageModel {
	if view.model != none { return view.model.clone() }
	return none
}

fn view_callback(view &MatchView) ?arc.Arc[OnToggleFavorite] {
	if view.callback != none { return view.callback.clone() }
	return none
}

fn invoke_favorite(callback arc.Arc[OnToggleFavorite], model LanguageModel, favorite bool, mut runtime Runtime) {
	callback.get().call(callback.get().id, model, favorite, mut runtime)
}

pub fn (view &MatchView) toggle_favorite(mut picker LanguageModelPicker, mut runtime Runtime) bool {
	owner := view.owner.upgrade() or { return false }
	if !picker_matches(owner, &picker.owner) { return false }
	model := view_model(view) or { return false }
	callback := view_callback(view) or { return false }
	invoke_favorite(callback, model, !view.is_favorite, mut runtime)
	runtime.refreshes++
	picker.update_query(picker.query.clone(), mut runtime)
	return true
}

pub struct ModelSelectorFooter implements Owned {
pub:
	focus  arc.Arc[FocusToken]
	action string = 'agent::OpenSettings'
}

pub fn (delegate &LanguageModelPickerDelegate) render_footer() ?ModelSelectorFooter {
	if !delegate.popover_styles { return none }
	return ModelSelectorFooter{ focus: delegate.focus.clone() }
}

pub fn (footer &ModelSelectorFooter) click(mut runtime Runtime) {
	runtime.settings_actions << footer.focus.get().id
}

pub struct ModelSelectorHeader implements Owned {
pub:
	title     string
	separated bool
}

pub struct ModelSelectorListItem implements Owned {
pub:
	id          int
	label       string
	icon        ?IconOrSvg
	is_selected bool
	is_focused  bool
	is_latest   bool
	is_favorite bool
	cost_info   ?string
}

pub struct ModelSelectorTooltip implements Copy {
pub:
	show_cycle_row bool
}

pub fn toggle_in_settings(model LanguageModel, favorite bool, mut runtime Runtime) {
	runtime.favorite_toggles << FavoriteToggle{ model: model, favorite: favorite }
}

pub struct MenuState implements Owned {
pub:
	deployed arc.Atomic[bool]
}

pub struct LanguageModelSelector implements Owned {
	menu_handle arc.Arc[MenuState]
pub mut:
	picker        LanguageModelPicker
	cycle_enabled bool = true
}

pub fn new_selector(picker LanguageModelPicker) LanguageModelSelector {
	return LanguageModelSelector{ picker: picker, menu_handle: arc.new(MenuState{ deployed: arc.new_atomic(false) }) }
}

pub fn (selector &LanguageModelSelector) toggle(mut runtime Runtime) {
	state := selector.menu_handle.get()
	state.deployed.store(!state.deployed.load())
	runtime.menu_toggles++
}

pub fn (selector &LanguageModelSelector) active_model(runtime &Runtime) ?LanguageModel {
	return selector.picker.delegate.active_model(runtime)
}

pub fn (mut selector LanguageModelSelector) cycle_favorite_models(mut runtime Runtime) {
	if selector.cycle_enabled { selector.picker.delegate.cycle_favorite_models(mut runtime) }
}

pub fn (selector LanguageModelSelector) cycle_favorite_models_enabled(enabled bool) LanguageModelSelector {
	mut result := selector
	result.cycle_enabled = enabled
	return result
}

struct Presentation implements Owned {
	name string
	icon ?IconOrSvg
}

fn active_presentation(active ?LanguageModel, runtime &Runtime) Presentation {
	if model := active { return present_model(model, runtime) }
	return Presentation{ name: 'Select a Model' }
}

fn present_model(model LanguageModel, runtime &Runtime) Presentation {
	model_name := model.name.clone()
	mut icon := ?IconOrSvg(none)
	for i in 0 .. runtime.providers.len {
		if runtime.providers[i].id == model.provider_id {
			icon = runtime.providers[i].icon.clone()
			break
		}
	}
	drop_owned(model)
	return Presentation{ name: model_name, icon: icon }
}

fn presentation_icon(value &Presentation) ?IconOrSvg {
	if value.icon != none { return value.icon.clone() }
	return none
}

pub struct SelectorView implements Owned {
	picker      arc.Arc[PickerToken]
	menu_handle arc.Arc[MenuState]
pub:
	button_id     string = 'active-model'
	model_name    string
	provider_icon ?IconOrSvg
	color         string
	label_size    string = 'Small'
	icon_size     string = 'XSmall'
	end_icon      string = 'ChevronDown'
	tooltip       ModelSelectorTooltip
	anchor        string = 'TopRight'
	offset_x      f32
	offset_y      f32 = 2
}

pub fn (selector &LanguageModelSelector) render(runtime &Runtime) SelectorView {
	presentation := active_presentation(selector.active_model(runtime), runtime)
	view := SelectorView{
		picker:        selector.picker.owner.clone()
		menu_handle:   selector.menu_handle.clone()
		model_name:    presentation.name.clone()
		provider_icon: presentation_icon(&presentation)
		color:         if selector.menu_handle.get().deployed.load() { 'Accent' } else { 'Muted' }
		tooltip:       ModelSelectorTooltip{ show_cycle_row: selector.cycle_enabled && selector.picker.delegate.favorites_count() > 1 }
	}
	drop_owned(presentation)
	return view
}

pub fn (view &SelectorView) toggle(mut runtime Runtime) {
	state := view.menu_handle.get()
	state.deployed.store(!state.deployed.load())
	runtime.menu_toggles++
}
