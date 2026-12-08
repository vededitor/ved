// SPDX-License-Identifier: GPL-3.0-or-later
module predictionsynthesis

pub fn build_prompt(repo_url &string, commit &CommitInfo) string {
	return 'You are analyzing a git commit to construct a realistic edit prediction example.

Your goal is to tell the story of a programmer\'s editing session: what sequence
of changes did they make, and what change logically comes next? We use these examples
to train a model to predict edits, so the quality of the EDIT HISTORY is what matters most.

An edit prediction example consists of:
1. **Edit History**: 2-6 hunks showing what the programmer did BEFORE making the expected patch.
   This is the most important part - it must tell a coherent story of the changes leading up to the prediction.
2. **Expected Patch**: One small hunk that logically follows from the edit history.

Both single-file and multi-file patterns are acceptable.

## What Makes a Good Example

The edit history should read like a story: "First the programmer changed X, then Y, then Z, and now they need to change W."

GOOD examples (rich sequences with 3+ steps):
- Removing a parameter: docstring update → constructor change → field removal → (predict) usage site update
- Adding a feature: type definition → first usage → second usage → (predict) third usage
- Bug fix pattern: fix in file A → fix in file B → fix in file C → (predict) fix in file D

BAD examples (respond NO_PATTERN):
- Commits where all changes are independent (no narrative thread)
- Simple find-and-replace (renaming, version bumps)
- Documentation-only or config-only changes
- Changes where you can only find 1-2 hunks for the edit history

## Commit Information

Repository: ${*repo_url}
Commit: ${commit.sha}
Message: ${commit.message}

## Diff (30 lines context)

```diff
${commit.expanded_diff}
```

## Your Task

First, THINK through whether this commit can support a good example:

1. What is the high-level pattern in this commit?
2. Can you identify at least 3 related hunks (2 or more for edit history + 1 for expected patch)?
3. What would be the narrative? (First... then... then... finally predict...)
4. Which specific hunk should be the expected patch (the "punchline")?

If you cannot construct a coherent 3+ hunk story, respond with just:
NO_PATTERN: <brief reason>

If you CAN construct a good example, respond in this format:

ANALYSIS:
Pattern: <one sentence describing the pattern>
Steps:
1. <file:line-range> - <what this hunk does>
2. <file:line-range> - <what this hunk does>
3. <file:line-range> - <what this hunk does>
4. [EXPECTED PATCH] <file:line-range> - <what this hunk does>

NAME: <short description, like a commit message, under 60 chars>

EDIT_HISTORY:

Hunk 1:
```diff
--- a/src/models/user.py
+++ b/src/models/user.py
@@ -15,7 +15,6 @@ class User:
     """A user in the system.

     Attributes:
-        email: The user\'s email address.
         name: The user\'s display name.
     """
```

Hunk 2:
```diff
--- a/src/models/user.py
+++ b/src/models/user.py
@@ -25,10 +24,9 @@ class User:
     def __init__(
         self,
         name: str,
-        email: str,
         created_at: datetime,
     ):
         self.name = name
-        self.email = email
         self.created_at = created_at
```

Hunk 3:
```diff
--- a/src/api/handlers.py
+++ b/src/api/handlers.py
@@ -42,7 +42,6 @@ def create_user(request):
     data = request.json()
     user = User(
         name=data["name"],
-        email=data["email"],
         created_at=datetime.now(),
     )
     return user.save()
```

EXPECTED_PATCH:
```diff
--- a/src/api/handlers.py
+++ b/src/api/handlers.py
@@ -58,7 +57,6 @@ def update_user(request, user_id):
     user = User.get(user_id)
     user.name = data.get("name", user.name)
-    user.email = data.get("email", user.email)
     user.save()
     return user
```

## Requirements for the diffs

Edit history:
- MUST have 3-6 hunks (if you cannot find 3+, respond NO_PATTERN instead)
- Each hunk needs file headers (--- a/path and +++ b/path)
- Hunks must be valid unified diffs that apply to the parent commit
- Order hunks as a programmer would naturally make the changes

Expected patch:
- Must be a SINGLE hunk from a SINGLE file
- Must be SMALL: 1-15 changed lines (not counting context)
- Must be clearly predictable from the edit history narrative
'
}
