module compliancegithub

pub struct GraphQLError implements IClone { pub: message string }
pub struct GraphQLResponse[T] { pub: data Maybe[T] errors Maybe[[]GraphQLError] }
pub fn into_data[T](response GraphQLResponse[T]) !T {
	mut owner := response
	defer { drop_owned(owner) }
	if errors := owner.errors.get() {
		if errors.len > 0 {
			mut messages := []string{cap: errors.len}
			for item in errors { messages << item.message.clone() }
			return error('GraphQL error: ${messages.join('; ')}')
		}
	}
	return owner.data.take() or { return error('GraphQL response contained no data') }
}
pub struct CommitMetadataResponse { pub: repository CommitMetadataBySha }
pub struct Nodes[T] { pub: nodes []T }
pub fn deserialize_nodes[T](wrapper Nodes[T]) []T { defer { drop_owned(wrapper) }; return wrapper.nodes.clone() }

const commit_fragment = '
            ... on Commit {
                author {
                    name
                    email
                    user { login }
                }
                authors(first: 10) {
                    nodes {
                        name
                        email
                        user { login }
                    }
                }
                signature {
                    isValid
                    signer { login }
                }
                additions
                deletions
            }
        '

pub fn build_commit_metadata_query(org &string, repo &string, shas &[]CommitSha) string {
	mut objects := []string{cap: shas.len}
	for sha in shas { objects << 'commit${sha.value}: object(oid: "${sha.value}") { ${commit_fragment} }' }
	return '{  repository(owner: "${*org}", name: "${*repo}") { ${objects.join('\n')}  } }'.replace('\n', '')
}
pub struct QueryBody { pub: query string }
// serde's generic JSON parsing is an explicit external decoder boundary.
pub interface GraphQLCodec[T] { decode(json &string) !GraphQLResponse[T] }
pub fn graphql[T](client &Client, query &QueryBody, codec &GraphQLCodec[T]) !T {
	response := client.native().graphql_await(client.handle(), query)!
	parsed := codec.decode(&response) or { return error('Failed to parse GraphQL response envelope: ${err.msg()}') }
	return into_data(parsed)
}

// This typed wire shape retains serde's renamed fields and absent-field
// defaults before converting into the internal owned model.
pub struct CommitMetadataWire {
pub:
	author CommitAuthor
	authors Nodes[CommitAuthor]
	signature Maybe[CommitSignature]
	additions u64
	deletions u64
}
pub fn metadata_from_wire(wire CommitMetadataWire) CommitMetadata {
	return CommitMetadata{author: wire.author.clone(), authors: wire.authors.nodes.clone(), commit_signature: wire.signature.clone(), added: wire.additions, deleted: wire.deletions}
}
