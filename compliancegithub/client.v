module compliancegithub

// Methods return the result of the source's awaited operation. Cold Task
// factories additionally retain the original argument borrows until execution.
pub interface GithubApiClient {
	get_pull_request(repo &Repository, number u64) !PullRequestData
	get_pull_request_reviews(repo &Repository, number u64) ![]PullRequestReview
	get_pull_request_comments(repo &Repository, number u64) ![]PullRequestComment
	get_commit_metadata(repo &Repository, shas &[]CommitSha) !CommitMetadataBySha
	get_commit_files(repo &Repository, sha &CommitSha) ![]CommitFileChange
	check_repo_write_permission(repo &Repository, login &GithubLogin) !bool
	add_label_to_issue(repo &Repository, label &string, number u64) !
}
pub fn (client &Client) get_pull_request(repo &Repository, number u64) !PullRequestData {
	pr := client.native().pull_request_await(client.handle(), repo.owner(), repo.name(), number)!
	mut labels := absent[[]string]()
	if raw := pr.labels.get() {
		mut names := []string{cap: raw.len}
		for label in raw { names << label.name.clone() }
		labels = some(names)
	}
	return PullRequestData{number: pr.number, user: pr.user.clone(), merged_by: pr.merged_by.clone(), labels: labels}
}
pub fn (client &Client) get_pull_request_reviews(repo &Repository, number u64) ![]PullRequestReview {
	page := client.native().page_await(client.handle(), .reviews, repo.owner(), repo.name(), number, page_size)!
	items := client.get_all(page)!
	mut reviews := []PullRequestReview{cap: items.len}
	for item in items {
		match item {
			NativeReview {
				mut state := ?ReviewState(none)
				if raw := item.state { state = if raw == .approved { ReviewState.approved } else { ReviewState.other } }
				mut association := ?AuthorAssociation(none)
				if raw := item.association { association = convert_author_association(raw) }
				reviews << PullRequestReview{user: item.user.clone(), state: state, body_text: item.body.clone(), association: association}
			}
			else { return error('native review page contained another item type') }
		}
	}
	return reviews
}
pub fn (client &Client) get_pull_request_comments(repo &Repository, number u64) ![]PullRequestComment {
	page := client.native().page_await(client.handle(), .comments, repo.owner(), repo.name(), number, page_size)!
	items := client.get_all(page)!
	mut comments := []PullRequestComment{cap: items.len}
	for item in items {
		match item {
			NativeComment {
				mut association := ?AuthorAssociation(none)
				if raw := item.association { association = convert_author_association(raw) }
				comments << PullRequestComment{user: item.user.clone(), body_text: item.body.clone(), association: association}
			}
			else { return error('native comment page contained another item type') }
		}
	}
	return comments
}
struct MetadataCodec['a] { api &'a NativeApi @[required] }
fn (codec &MetadataCodec) decode(text &string) !GraphQLResponse[CommitMetadataResponse] { return codec.api.decode_metadata(text) }
pub fn (client &Client) get_commit_metadata(repo &Repository, shas &[]CommitSha) !CommitMetadataBySha {
	query := QueryBody{query: build_commit_metadata_query(repo.owner(), repo.name(), shas)}
	codec := MetadataCodec{api: client.native()}
	response := graphql[CommitMetadataResponse](client, &query, &codec)!
	return response.repository
}
pub fn (client &Client) get_commit_files(repo &Repository, sha &CommitSha) ![]CommitFileChange {
	mut response := client.native().commit_files_await(client.handle(), repo.owner(), repo.name(), sha.as_str())!
	return response.take() or { return []CommitFileChange{} }
}
pub fn (client &Client) check_repo_write_permission(repo &Repository, login &GithubLogin) !bool {
	// Check org membership first - we save ourselves a few request that way
	page := client.native().page_await(client.handle(), .members, repo.owner(), repo.name(), 0, page_size)!
	members := client.get_all(page)!
	for member in members {
		match member {
			GithubUser { if member.login == *login.as_str() { return true } }
			else { return error('native member page contained another item type') }
		}
	}
	// TODO: octocrab fails to deserialize the permission response and
	// does not adhere to the scheme laid out at
	// https://docs.github.com/en/rest/collaborators/collaborators?apiVersion=2026-03-10#get-repository-permissions-for-a-user
	path := '/repos/${*repo.owner()}/${*repo.name()}/collaborators/${*login.as_str()}/permission'
	permission := client.native().permission_await(client.handle(), &path)!
	return permission == 'admin' || permission == 'write'
}
pub fn (client &Client) add_label_to_issue(repo &Repository, label &string, number u64) ! {
	labels := [label.clone()]
	client.native().add_labels_await(client.handle(), repo.owner(), repo.name(), number, &labels)!
}

fn execute_pull(client &Client, owner &string, name &string, _ &string, _ &[]CommitSha, number u64) !PullRequestData { repo := repository(owner, name); return client.get_pull_request(&repo, number) }
fn execute_reviews(client &Client, owner &string, name &string, _ &string, _ &[]CommitSha, number u64) ![]PullRequestReview { repo := repository(owner, name); return client.get_pull_request_reviews(&repo, number) }
fn execute_comments(client &Client, owner &string, name &string, _ &string, _ &[]CommitSha, number u64) ![]PullRequestComment { repo := repository(owner, name); return client.get_pull_request_comments(&repo, number) }
fn execute_metadata(client &Client, owner &string, name &string, _ &string, shas &[]CommitSha, _ u64) !CommitMetadataBySha { repo := repository(owner, name); return client.get_commit_metadata(&repo, shas) }
fn execute_files(client &Client, owner &string, name &string, text &string, _ &[]CommitSha, _ u64) ![]CommitFileChange { repo := repository(owner, name); sha := commit_sha(text.clone()); return client.get_commit_files(&repo, &sha) }
fn execute_permission(client &Client, owner &string, name &string, text &string, _ &[]CommitSha, _ u64) !bool { repo := repository(owner, name); login := github_login(text.clone()); return client.check_repo_write_permission(&repo, &login) }
pub struct LabelAdded {}
fn execute_label(client &Client, owner &string, name &string, text &string, _ &[]CommitSha, number u64) !LabelAdded { repo := repository(owner, name); client.add_label_to_issue(&repo, text, number)!; return LabelAdded{} }
