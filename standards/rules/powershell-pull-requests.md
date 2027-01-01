# Branches, commits, and pull requests

These rules apply when you commit or open a pull request in a repository that uses these standards.
They match the history of those repositories, so a new pull request reads like the earlier ones.

## Rules

### Branch

- **PRQ-01** Never commit to the default branch. Before you start work, run `git fetch`. Make sure
  that the local default branch is not behind the remote. Then branch from the up-to-date default
  branch.
- **PRQ-02** Name the branch `<type>/<short-kebab-description>`, with the same type as the title. A
  release branch is `release/vX.Y.Z`.
- **PRQ-03** Put one concern in each branch. When you find an unrelated fix, give it its own branch
  and pull request.

### Commit messages and titles

- **PRQ-10** Use Conventional Commits, `<type>(<scope>): <subject>`, for commit messages and for the
  title of the pull request. A squash merge turns the title into the commit on the default branch.
- **PRQ-11** The type is `feat`, `fix`, `docs`, `refactor`, `test`, `perf`, `ci`, `build`, or
  `chore`. A release has the form `release: X.Y.Z`. The subject is imperative and in lower case. It
  has at most 72 characters and no period at the end.
- **PRQ-12** Wrap the body of a commit message at 72 columns. In that body, explain why the change
  was necessary. Mark a breaking change with `!` after the type or scope and with a
  `BREAKING CHANGE:` footer. The footer says what a caller must do. You MUST NOT wrap a pull request
  description or a comment that way. There, write each paragraph and each list item on one line.
- **PRQ-13** Commits, titles, pull request bodies, and files MUST NOT contain AI tool attribution:
  no `Co-Authored-By` trailer for a tool, and no "Generated with" footer.

### A reader who was not there

- **PRQ-20** Describe the change, not the session: what the code does now and why. Do not say how
  the work unfolded. Mention a rejected approach only when a reviewer would otherwise ask about it.
- **PRQ-21** Write about the code in the third person. These MUST NOT appear:

  - A conversational voice.
  - A reference that a stranger cannot resolve.
  - A mention of an AI tool or a chat.
  - Hedging.

### Before opening the pull request

- **PRQ-30** Run the checks of the repository locally with the commands that CI runs. Report each
  result as it was. The minimum is PSScriptAnalyzer and Pester. When Markdown changed, also run
  markdownlint. Write a skipped or failing check as skipped or failing.
- **PRQ-31** When the repository keeps a `CHANGELOG.md`, add the change under `## [Unreleased]`. Use
  the Keep a Changelog section that fits: `Added`, `Changed`, `Fixed`, `Removed`, `Deprecated`, or
  `Security`. Write the entry for a person who uses the module.
- **PRQ-32** When the signature of a public function changed, update the help Markdown of the
  function under `docs/`.
- **PRQ-33** In a repository that installs these standards, you MUST NOT edit the installed files.
  Change them in the standards repository. A file that belongs to the project is the exception.
- **PRQ-34** When a check fails and you cannot correct it, open the pull request as a draft. Name
  the check in the body.
- **PRQ-35** When a change applies a layout or length rule across existing code, say under
  Verification how you checked the meaning. A check that now passes does not show that the meaning
  is the same.

### Body

- **PRQ-40** The body has the sections Summary, Changes, Verification, and Notes, in that order.
  Omit a section only when it would be empty.

### After opening

- **PRQ-50** Watch the checks. When a check fails, read its log. Fix the cause. Then push to the
  same branch.
- **PRQ-51** Annotate the diff. Leave inline review comments on the lines whose reason the code does
  not make plain. Post them as one review with the `COMMENT` event.
- **PRQ-52** Unless the user asks, do not do any of these:

  - Merge your own pull request.
  - Force-push a branch that someone reviewed.
  - Delete a branch.

## Notes and examples

**PRQ-01.** A local clone can be many merges behind and not show it. `git status` and `git log`
compare with the last fetched state, not with the remote. Work that starts from a branch that is
behind the remote conflicts with everything that was merged since. The conflict appears only when
you open the pull request.

```powershell
& git fetch origin
$behind = & git rev-list --count 'HEAD..origin/main'
if ([int]$behind -gt 0) {
    throw "The local branch is $behind commit(s) behind origin/main. Update it before starting."
}
```

**PRQ-10 to PRQ-12.** The scope is optional. It names the area that changed, in lower case:
`feat(graph)`, `fix(release)`, `docs(pester)`. The subject says what the change does, not which
files it touched.

**PRQ-12.** In a pull request description or a comment, GitHub shows each line break inside a
paragraph or a list item. In a Markdown file of a repository, it joins the lines. Text that is
wrapped like those files thus becomes short broken lines after you post it.

This was measured on 2026-11-18 with GitHub's Markdown API. `gfm` mode, which renders a comment,
gave one `<br>` for each wrapped line. `markdown` mode, which renders a file, gave none. A
description that was wrapped at 100 columns had 67 such breaks.

**PRQ-20, PRQ-21.** Commit messages and pull requests are permanent records. People who never saw
the conversation read them months later.

- Write "Adds", "Fixes", "The gate now fails when". Do not write "as discussed", "you asked",
  "I noticed", "let me know", or "we decided".
- Do not write "the earlier issue", "the approach above", or a name that was made up during the
  work. Link an issue, a pull request, a commit, or a file, or describe the thing itself.
- Do not hedge for the person at the keyboard, as in "should work now".
- Expand an acronym on first use. Name the command or the setting that is involved.

As a quick check, imagine the text in a changelog. If it reads oddly there, rewrite it.

**PRQ-33.** The next update replaces each installed file. It has one of these marks:

- A "Generated from" notice.
- A name, or a folder in its path, that starts with `powershell-`.
- A path under `.github/instructions/pester-supporting-docs/`.

No update replaces `.github/powershell-attribution.md`, or a file of the credential scan without a
notice. A repository that has `.github/workflows/sync-copilot-standards.yml` installs these
standards, and each run of that workflow replaces the installed files.

**PRQ-35.** A check for line length or synopsis length also passes for text that was cut until it
fit. Compare each text that the change shortened with what it said before. Such a text is, for
example, a synopsis, an error message, a comment, or the justification of a suppression. Say that
you did this, and for how many of them. The text itself keeps its content, as STY-09 and DOC-10 ask.

**PRQ-40.** Use this shape:

```markdown
## Summary

What changed and why, in a few sentences. Lead with the problem it solves.

## Changes

- One bullet for each change a reviewer should know about.

## Verification

- The commands that were run and their results, for example "Pester: 248 passed, 0 failed".
- For a test that guards a fix or a rule, the change to the code that made the test fail, one for
  each part of a contract test (TST-18).
- Anything that could not be verified, stated plainly.

## Notes

- Merge order, follow-ups, or decisions left for the reviewer.
```

In the Summary, link the issue that the pull request resolves with `Closes #123`. When the pull
request depends on another one, say which one merges first.

**PRQ-51.** Decide first where each explanation belongs:

- Why the code is the way it is belongs in a code comment, because it must stay true as long as the
  code does.
- Why the code changed belongs in a review comment, because it describes this change and would go
  stale in the code.

For example, a reason of the second kind explains one of these:

- A deleted guard.
- A changed default.
- A test expectation that moved.
- A workaround for a tool.
- A value chosen from several reasonable ones.

Skip a line whose reason is already plain. Do not restate what a line does. A pull request with
nothing to explain needs no annotations.

`gh pr review` cannot comment on lines, so use the REST API:

```powershell
$review = @{
    commit_id = (& gh pr view $number --json headRefOid --jq '.headRefOid')
    event = 'COMMENT'
    body = 'Notes on the lines whose reason the diff does not show.'
    comments = @(
        @{ path = 'Public/Get-Thing.ps1'; line = 42; side = 'RIGHT'; body = 'Why this line changed.' }
    )
}
# ConvertTo-Json stops at a depth of 2 by default, which would turn each comment into a string.
$json = $review | ConvertTo-Json -Depth 5
$json | & gh api --method POST "repos/$owner/$repository/pulls/$number/reviews" --input -
```

`line` is the line number in the file as the pull request leaves it, with `side = 'RIGHT'`. For a
deleted line, use its number in the old file with `side = 'LEFT'`. A comment must be on a line that
is inside the diff.
