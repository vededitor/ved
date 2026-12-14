module remoteglobalskills

// Source comments: crates/remote_server/src/global_skills.rs @ 1ee5d079e0c70319134f3579db345be210b808bb
// L14: Serves the remote machine's `~/.agents/skills` to the client.
// L51: Only the frontmatter is sent. The agent reads a skill's body when it's used.
// L66: Tells the client when global skills change, until the skills
// L67: directory is removed. The next request watches it again.
// L117: Only a direct child of the skills directory may be trashed.
