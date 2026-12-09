module xtaskbumpversion

const extract_versions_script = 'version=\$(script/get-crate-version zed)
major=\$(echo "\$version" | cut -d. -f1)
minor=\$(echo "\$version" | cut -d. -f2)

channel=\$(cat crates/zed/RELEASE_CHANNEL)
if [[ "\$channel" != "dev" && "\$channel" != "nightly" ]]; then
    echo "::error::release channel on main should be dev or nightly, found: \$channel"
    exit 1
fi

# Next main version after bump
next_version="\${major}.\$((minor + 1)).0"
next_major=\$(echo "\$next_version" | cut -d. -f1)
next_minor=\$(echo "\$next_version" | cut -d. -f2)
pr_branch="bump-zed-to-v\${next_major}.\${next_minor}.0"

# New preview branch from current main
preview_branch="v\${major}.\${minor}.x"
preview_tag="v\${version}-pre"

# Current preview to promote to stable — derive branch from released preview version
released_preview=\$(script/get-released-version preview)
if [[ -z "\$released_preview" ]]; then
    echo "::error::could not determine released preview version"
    exit 1
fi
stable_major=\$(echo "\$released_preview" | cut -d. -f1)
stable_minor=\$(echo "\$released_preview" | cut -d. -f2)
stable_branch="v\${stable_major}.\${stable_minor}.x"

# Final validation
for var in next_version pr_branch preview_branch preview_tag stable_branch; do
    if [[ -z "\${!var}" ]]; then
        echo "::error::failed to compute \$var"
        exit 1
    fi
done

{
    echo "next_version=\$next_version"
    echo "pr_branch=\$pr_branch"
    echo "preview_branch=\$preview_branch"
    echo "preview_tag=\$preview_tag"
    echo "stable_branch=\$stable_branch"
} >> "\$GITHUB_OUTPUT"

echo "Resolved: next=\$next_version preview=\$preview_branch(\$preview_tag) stable=\$stable_branch pr=\$pr_branch"
'

const read_stable_version_script = 'stable_version=\$(script/get-crate-version zed)
{
    echo "stable_tag=v\${stable_version}"
} >> "\$GITHUB_OUTPUT"
'
