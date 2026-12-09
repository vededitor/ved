// SPDX-License-Identifier: GPL-3.0-or-later
// Translated from tooling/xtask/src/tasks/gpui/publish_plan.rs at 1ee5d079.
module gpuipublishplan

import net.urllib

pub struct GitRepository {
pub:
	owner string
	repo string
	revision string
}

pub fn new_git_repository(repository &string, revision &string) !GitRepository {
	url := urllib.parse(repository) or { return error('invalid Git repository URL: ${err}') }
	if url.scheme.len == 0 { return error('invalid Git repository URL: relative URL without a base') }
	if url.host.len == 0 || url.hostname().to_lower() != 'github.com' {
		return error('expected a GitHub repository, got ${*repository}')
	}
	path := url.escaped_path().trim('/')
	split := path.index('/') or {
		return error('repository URL must contain an owner and repository name')
	}
	owner := path[..split]
	mut repo := path[split + 1..]
	if repo.ends_with('.git') { repo = repo[..repo.len - 4] }
	if owner.len == 0 || repo.len == 0 || repo.contains('/') {
		return error('expected an owner/repo path, got ${*repository}')
	}
	if revision.len != 40 || !revision.bytes().all(it.is_hex_digit()) {
		return error('invalid resolved revision for ${*repository}: expected a full 40-character Git SHA')
	}
	return GitRepository{owner: owner, repo: repo, revision: revision.clone()}
}

pub enum RepositoryKind { workspace git }
pub struct Repository implements Owned {
pub:
	kind RepositoryKind
	git GitRepository
}

pub fn workspace() Repository { return Repository{} }
pub fn fork(repository &string, revision &string) !Repository {
	return Repository{kind: .git, git: new_git_repository(repository, revision)!}
}

// The source borrows immutable repository/name values. Retained snapshots keep
// those values safe with the current V checker, which misses owner consumption
// while a returned aggregate still holds a reference. See the adapter guide.
pub struct CratePublishInfo implements Owned {
pub:
	repository Repository
	original_name string
}
pub fn (repository &Repository) publish_info(name &string) CratePublishInfo {
	return CratePublishInfo{repository: Repository{kind: repository.kind,
		git: GitRepository{owner: repository.git.owner.clone(), repo: repository.git.repo.clone(),
			revision: repository.git.revision.clone()}}, original_name: name.clone()}
}

pub fn (repository &Repository) name() string {
	return if repository.kind == .workspace { 'zed-industries/zed'.to_owned() }
		else { '${repository.git.owner}/${repository.git.repo}' }
}

pub fn (repository &Repository) target_name(name &string) string {
	if repository.kind == .workspace {
		if *name == 'gpui_macros' { return 'gpui-macros'.to_owned() }
		if *name == 'gpui' || name.starts_with('gpui_') { return name.clone() }
		return 'gpui_${*name}'
	}
	if name.starts_with('zed-') { return name.clone() }
	return 'zed-${*name}'
}

pub struct GpuiArgs { pub: sha string dry_run bool }
pub fn (repository &Repository) display(args &GpuiArgs) string {
	if repository.kind == .workspace { return '${repository.name()}@${args.sha}' }
	return '${repository.name()}@${repository.git.revision}'
}

pub enum SourceKind { workspace git registry other }
pub struct Package implements IClone {
pub:
	name string
	source_kind SourceKind
	source_display string
	repository_url string
	resolved_revision string
}
pub struct PackageGraph { pub: packages []Package }
pub struct PublishPlanEntry {
pub:
	package Package
	repository Repository
}

// crate_graph::gpui_crates is in another source file. The adapter supplies its
// selected package indices in DependencyDirection::Reverse order.
pub interface CrateGraphHost {
	gpui_crates_reverse(graph &PackageGraph) ![]int
}
pub struct MissingCrateGraphHost {}
pub fn (_ &MissingCrateGraphHost) gpui_crates_reverse(_ &PackageGraph) ![]int {
	return error('GPUI crate-graph adapter is not connected')
}

pub fn build_publish_plan(graph &PackageGraph, host &CrateGraphHost) ![]PublishPlanEntry {
	indices := host.gpui_crates_reverse(graph)!
	mut plan := []PublishPlanEntry{}
	for index in indices {
		if index < 0 || index >= graph.packages.len { return error('crate-graph adapter returned an invalid package index') }
		package := &graph.packages[index]
		repository := match package.source_kind {
			.workspace { workspace() }
			.git { fork(&package.repository_url, &package.resolved_revision)! }
			else { return error('unexpected source for GPUI crate ${package.name}: ${package.source_display}') }
		}
		plan << PublishPlanEntry{package: package.clone(), repository: repository}
	}
	return plan
}
