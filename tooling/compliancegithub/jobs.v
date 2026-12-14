module compliancegithub

// Cold operations own immutable request snapshots and a shared client. This
// avoids returned aggregates with unchecked nested reference lifetimes.
pub struct Task[T] implements Owned, Drop {
mut:
 context Client @[required]
 owner string
 name string
 text string
 shas []CommitSha
 number u64
 operation fn (&Client, &string, &string, &string, &[]CommitSha, u64) !T @[required]
 released bool
}
pub fn (mut task Task[T]) drop[T]() {
 if task.released { return }
 task.released = true
 task.context.drop()
 drop_owned(task.shas)
 unsafe { task.owner.free(); task.name.free(); task.text.free() }
}
pub fn run[T](task Task[T]) !T {
	defer { drop_owned(task) }
 return task.operation(&task.context, &task.owner, &task.name, &task.text, &task.shas, task.number)
}

pub struct ClientInitTask implements Owned, Drop {
mut:
	runtime Runtime @[required]
	app_id u64
	key string
	org string
	released bool
}
pub fn request_new_client(runtime &Runtime, app_id u64, key &string, org &string) ClientInitTask {
	return ClientInitTask{runtime: runtime.clone(), app_id: app_id, key: key.clone(), org: org.clone()}
}
pub fn (mut task ClientInitTask) drop() {
	if task.released { return }
	task.released = true
	task.runtime.drop()
	unsafe { task.key.free(); task.org.free() }
}
pub fn run_client(task ClientInitTask) !Client {
	return new_client(&task.runtime, task.app_id, &task.key, &task.org)
}

pub fn (client &Client) request_pull_request(repo &Repository, number u64) Task[PullRequestData] {
	return Task[PullRequestData]{context: client.clone(), owner: repo.owner().clone(), name: repo.name().clone(), text: '', shas: []CommitSha{}, number: number, operation: execute_pull}
}

pub fn (client &Client) request_reviews(repo &Repository, number u64) Task[[]PullRequestReview] {
	return Task[[]PullRequestReview]{context: client.clone(), owner: repo.owner().clone(), name: repo.name().clone(), text: '', shas: []CommitSha{}, number: number, operation: execute_reviews}
}

pub fn (client &Client) request_comments(repo &Repository, number u64) Task[[]PullRequestComment] {
	return Task[[]PullRequestComment]{context: client.clone(), owner: repo.owner().clone(), name: repo.name().clone(), text: '', shas: []CommitSha{}, number: number, operation: execute_comments}
}

pub fn (client &Client) request_metadata(repo &Repository, shas &[]CommitSha) Task[CommitMetadataBySha] {
	return Task[CommitMetadataBySha]{context: client.clone(), owner: repo.owner().clone(), name: repo.name().clone(), text: '', shas: shas.clone(), number: 0, operation: execute_metadata}
}

pub fn (client &Client) request_files(repo &Repository, sha &CommitSha) Task[[]CommitFileChange] {
	return Task[[]CommitFileChange]{context: client.clone(), owner: repo.owner().clone(), name: repo.name().clone(), text: sha.as_str().clone(), shas: []CommitSha{}, number: 0, operation: execute_files}
}

pub fn (client &Client) request_permission(repo &Repository, login &GithubLogin) Task[bool] {
	return Task[bool]{context: client.clone(), owner: repo.owner().clone(), name: repo.name().clone(), text: login.as_str().clone(), shas: []CommitSha{}, number: 0, operation: execute_permission}
}

pub fn (client &Client) request_label(repo &Repository, label &string, number u64) Task[LabelAdded] {
	return Task[LabelAdded]{context: client.clone(), owner: repo.owner().clone(), name: repo.name().clone(), text: label.clone(), shas: []CommitSha{}, number: number, operation: execute_label}
}
