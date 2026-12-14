module compliancegithub

pub const pr_review_label = 'PR state:needs review'

// Addressable zero/one storage preserves Option<&T> without borrowing a
// temporary unwrapped V option. Values remain owned by their enclosing model.
pub struct Maybe[T] implements IClone, Owned, Drop {
mut:
	values []T
}
pub fn (mut value Maybe[T]) drop[T]() { drop_owned(value.values) }
pub fn some[T](value T) Maybe[T] { return Maybe[T]{values: [value]} }
pub fn absent[T]() Maybe[T] { return Maybe[T]{} }
pub fn (value &'a Maybe[T]) get['a, T]() ?&'a T {
	if value.values.len == 0 { return none }
	return &value.values[0]
}
pub fn (value &Maybe[T]) present[T]() bool { return value.values.len > 0 }
pub fn (mut value Maybe[T]) take[T]() ?T {
	if value.values.len == 0 { return none }
	return value.values.pop()
}

pub struct GithubUser implements IClone { pub: login string }
pub struct PullRequestData implements IClone {
pub:
	number u64
	user Maybe[GithubUser]
	merged_by Maybe[GithubUser]
	labels Maybe[[]string]
}
pub enum ReviewState { approved other }
pub enum AuthorAssociation { owner member collaborator contributor first_time_contributor first_timer mannequin none }
pub fn (association AuthorAssociation) has_write_access() bool { return association in [.owner, .member, .collaborator] }

pub interface Approvable {
	author_login() ?&string
	review_state() ?ReviewState
	body() ?&string
	author_association() ?AuthorAssociation
}
pub struct PullRequestReview implements IClone {
pub:
	user Maybe[GithubUser]
	state ?ReviewState
	body_text Maybe[string]
	association ?AuthorAssociation
}
pub fn with_body(review PullRequestReview, body string) PullRequestReview {
	return PullRequestReview{user: review.user.clone(), state: review.state, body_text: some(body), association: review.association}
}
pub fn (review &'a PullRequestReview) author_login['a]() ?&'a string {
	user := review.user.get() or { return none }; return &user.login
}
pub fn (review &PullRequestReview) review_state() ?ReviewState { return review.state }
pub fn (review &'a PullRequestReview) body['a]() ?&'a string { return review.body_text.get() }
pub fn (review &PullRequestReview) author_association() ?AuthorAssociation { return review.association }

pub struct PullRequestComment implements IClone {
pub:
	user GithubUser
	body_text Maybe[string]
	association ?AuthorAssociation
}
pub fn (comment &'a PullRequestComment) author_login['a]() ?&'a string { return &comment.user.login }
pub fn (_ &PullRequestComment) review_state() ?ReviewState { return none }
pub fn (comment &'a PullRequestComment) body['a]() ?&'a string { return comment.body_text.get() }
pub fn (comment &PullRequestComment) author_association() ?AuthorAssociation { return comment.association }

pub struct GithubLogin implements IClone { login string }
pub fn github_login(login string) GithubLogin { return GithubLogin{login: login} }
pub fn (login &'a GithubLogin) as_str['a]() &'a string { return &login.login }
pub fn (login &GithubLogin) str() string { return '@${login.login}' }
pub struct CommitAuthor implements IClone {
pub:
	name string
	email string
	github_user Maybe[GithubLogin]
}
pub fn (author &'a CommitAuthor) user['a]() ?&'a GithubLogin { return author.github_user.get() }
pub fn (author &CommitAuthor) equals(other &CommitAuthor) bool {
	if left := author.user() { if right := other.user() { return *left.as_str() == *right.as_str() } }
	return author.email == other.email || author.name == other.name
}
pub fn (author &CommitAuthor) str() string {
	if user := author.user() { return '${author.name} (${user.str()})' }
	return '${author.name} (${author.email})'
}
pub struct CommitSignature implements IClone { pub: valid bool signer_user Maybe[GithubLogin] }
pub fn (signature &CommitSignature) is_valid() bool { return signature.valid }
pub fn (signature &'a CommitSignature) signer['a]() ?&'a GithubLogin { return signature.signer_user.get() }
pub struct CommitFileChange implements IClone { pub: filename string }
pub struct CommitMetadata implements IClone {
pub:
	author CommitAuthor
	authors []CommitAuthor
	commit_signature Maybe[CommitSignature]
	added u64
	deleted u64
}
pub struct CoAuthors implements Owned { metadata CommitMetadata mut: index int }
pub fn (metadata &CommitMetadata) co_authors() ?CoAuthors {
	for i, author in metadata.authors {
		if !author.equals(&metadata.author) { return CoAuthors{metadata: metadata.clone(), index: i} }
	}
	return none
}
pub fn (mut authors CoAuthors) next() ?CommitAuthor {
	for authors.index < authors.metadata.authors.len {
		index := authors.index; authors.index++
		author := &authors.metadata.authors[index]
		if !author.equals(&authors.metadata.author) { return author.clone() }
	}
	return none
}
pub fn (metadata &'a CommitMetadata) primary_author['a]() &'a CommitAuthor { return &metadata.author }
pub fn (metadata &'a CommitMetadata) signature['a]() ?&'a CommitSignature { return metadata.commit_signature.get() }
pub fn (metadata &CommitMetadata) additions() u64 { return metadata.added }
pub fn (metadata &CommitMetadata) deletions() u64 { return metadata.deleted }

// Typed sibling replacement for git::CommitSha: the source constructor stores
// the supplied spelling without normalization or validation.
pub struct CommitSha implements IClone { value string }
pub fn commit_sha(value string) CommitSha { return CommitSha{value: value} }
pub fn (sha &'a CommitSha) as_str['a]() &'a string { return &sha.value }
pub struct CommitMetadataBySha implements IClone { pub: values map[string]CommitMetadata }
pub fn deserialize_metadata_keys(raw map[string]CommitMetadata) CommitMetadataBySha {
	mut values := map[string]CommitMetadata{}
	for key, value in raw {
		sha := if key.starts_with('commit') { key[6..] } else { key.clone() }
		values[sha] = value.clone()
	}
	return CommitMetadataBySha{values: values}
}

// Own immutable snapshots at aggregate-return boundaries; views borrow the owner.
pub struct Repository implements Owned, Drop { mut: owner_value string name_value string }
pub fn (mut repo Repository) drop() { unsafe { repo.owner_value.free(); repo.name_value.free() } }
pub fn repository(owner &string, name &string) Repository { return Repository{owner_value: owner.clone(), name_value: name.clone()} }
pub fn (repo &'a Repository) owner['a]() &'a string { return &repo.owner_value }
pub fn (repo &'a Repository) name['a]() &'a string { return &repo.name_value }
const zed_owner = 'zed-industries'
const zed_name = 'zed'
pub fn repository_static(owner &string, name &string) Repository { return repository(owner, name) }
pub fn zed_repository() Repository { return repository_static(&zed_owner, &zed_name) }
