module extensionbump

// Embedded Bash and JavaScript are retained as executable workflow payloads.

pub fn determine_tag_script() string {
	return 'EXTENSION_ID="\$(sed -n \'s/^id = "\\(.*\\)"/\\1/p\' < extension.toml | head -1 | tr -d \'[:space:]\')"

if [[ "\$WORKING_DIR" == "." || -z "\$WORKING_DIR" ]]; then
    TAG="v\${CURRENT_VERSION}"
else
    TAG="\${EXTENSION_ID}-v\${CURRENT_VERSION}"
fi

echo "tag=\${TAG}" >> "\$GITHUB_OUTPUT"
'
}

pub fn compare_versions_script() string {
	return 'CURRENT_VERSION="\$(sed -n \'s/^version = \\"\\(.*\\)\\"/\\1/p\' < extension.toml | tr -d \'[:space:]\')"

if [[ "\$GITHUB_EVENT_NAME" == "pull_request" ]]; then
    PR_FORK_POINT="\$(git merge-base origin/main HEAD)"
    git checkout "\$PR_FORK_POINT"
else
    git checkout "\$(git log -1 --format=%H)"~1
fi

PARENT_COMMIT_VERSION="\$(sed -n \'s/^version = \\"\\(.*\\)\\"/\\1/p\' < extension.toml | tr -d \'[:space:]\')"

[[ "\$CURRENT_VERSION" == "\$PARENT_COMMIT_VERSION" ]] && \\
    echo "version_changed=false" >> "\$GITHUB_OUTPUT" || \\
    echo "version_changed=true" >> "\$GITHUB_OUTPUT"

echo "current_version=\${CURRENT_VERSION}" >> "\$GITHUB_OUTPUT"
'
}

pub fn bump_version_script() string {
	return 'BUMP_FILES=("extension.toml")
if [[ -f "Cargo.toml" ]]; then
    BUMP_FILES+=("Cargo.toml")
fi

bump2version \\
    --search "version = \\"{current_version}"\\" \\
    --replace "version = \\"{new_version}"\\" \\
    --current-version "\$OLD_VERSION" \\
    --no-configured-files "\$BUMP_TYPE" "\${BUMP_FILES[@]}"

if [[ -f "Cargo.toml" ]]; then
    cargo +stable update --workspace
fi

NEW_VERSION="\$(sed -n \'s/^version = \\"\\(.*\\)\\"/\\1/p\' < extension.toml | tr -d \'[:space:]\')"
EXTENSION_ID="\$(sed -n \'s/^id = "\\(.*\\)"/\\1/p\' < extension.toml | head -1 | tr -d \'[:space:]\')"
EXTENSION_NAME="\$(sed -n \'s/^name = "\\(.*\\)"/\\1/p\' < extension.toml | head -1 | tr -d \'[:space:]\')"

if [[ "\$WORKING_DIR" == "." || -z "\$WORKING_DIR" ]]; then
    {
        echo "title=Bump version to \${NEW_VERSION}";
        echo "body=This PR bumps the version of this extension to v\${NEW_VERSION}";
        echo "branch_name=zed-zippy-autobump";
    } >> "\$GITHUB_OUTPUT"
else
    {
        echo "title=\${EXTENSION_ID}: Bump to v\${NEW_VERSION}";
        echo "body<<EOF";
        echo "This PR bumps the version of the \${EXTENSION_NAME} extension to v\${NEW_VERSION}.";
        echo "";
        echo "Release Notes:";
        echo "";
        echo "- N/A";
        echo "EOF";
        echo "branch_name=zed-zippy-\${EXTENSION_ID}-autobump";
    } >> "\$GITHUB_OUTPUT"
fi

echo "new_version=\${NEW_VERSION}" >> "\$GITHUB_OUTPUT"
'
}

pub fn get_extension_id_script() string {
	return 'EXTENSION_ID="\$(sed -n \'s/id = \\"\\(.*\\)\\"/\\1/p\' < extension.toml)"

echo "extension_id=\${EXTENSION_ID}" >> "\$GITHUB_OUTPUT"
'
}

pub fn enable_automerge_if_staff_script() string {
	return "const prNumber = process.env.PR_NUMBER;
if (!prNumber) {
    console.log('No pull request number set, skipping automerge.');
    return;
}

const author = process.env.GITHUB_ACTOR;
let isStaff = false;
try {
    const response = await github.rest.teams.getMembershipForUserInOrg({
        org: 'zed-industries',
        team_slug: 'staff',
        username: author
    });
    isStaff = response.data.state === 'active';
} catch (error) {
    if (error.status !== 404) {
        throw error;
    }
}

if (!isStaff) {
    console.log(`Actor \${author} is not a staff member, skipping automerge.`);
    return;
}

// Assign staff member responsible for the bump
const pullNumber = parseInt(prNumber);

await github.rest.issues.addAssignees({
    owner: 'zed-industries',
    repo: 'extensions',
    issue_number: pullNumber,
    assignees: [author]
});
console.log(`Assigned \${author} to PR #\${prNumber} in zed-industries/extensions`);

// Get the GraphQL node ID
const { data: pr } = await github.rest.pulls.get({
    owner: 'zed-industries',
    repo: 'extensions',
    pull_number: pullNumber
});

await github.graphql(`
    mutation(\$pullRequestId: ID!) {
        enablePullRequestAutoMerge(input: { pullRequestId: \$pullRequestId, mergeMethod: SQUASH }) {
            pullRequest {
                autoMergeRequest {
                    enabledAt
                }
            }
        }
    }
`, { pullRequestId: pr.node_id });

console.log(`Automerge enabled for PR #\${prNumber} in zed-industries/extensions`);
"
}
