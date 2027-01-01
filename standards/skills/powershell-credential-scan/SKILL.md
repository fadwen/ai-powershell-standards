---
name: powershell-credential-scan
description: Add a credential scan to the CI of a PowerShell project with betterleaks, gitleaks, or trufflehog, and deal with what it reports. Use when asked to add, set up, or repair secret scanning, credential scanning, or leak detection, or to handle the findings of such a scan.
---

# Add a credential scan

A credential that was committed stays in the repository after the commit that removes it. This skill
adds a scan of the history and the files to the CI of the project (CIC-23). The user chooses the
scanner. The skill also says what to do with the findings of the first run.

The installer of the standards installs the scan (step 3). It also writes the other files that the
standards own: the rules, the guides, the evidence files, and the skills. In a project that has an
earlier version of the standards, the run is thus also an update of them. Tell the user before you run
the installer.

Unless they are already loaded, read these files first:

- `.github/copilot-instructions.md`, or `AGENTS.md` when the repository has no such file
- `.github/instructions/powershell-cicd.instructions.md`
- `.github/instructions/powershell-security.instructions.md`.

Each statement about a scanner below was measured with betterleaks 2.0.3, gitleaks 8.30.1, and
trufflehog 3.101.0 on Linux, macOS, and Windows.

## Steps

1. Look for a scan that the project already has:
   - A workflow job or a hook that runs betterleaks, gitleaks, trufflehog, or another scanner.
   - Files such as `.betterleaks.toml`, `.gitleaks.toml`, and `.gitleaksignore`.

   When the scan works, leave it as it is. Unless the user asks for one of these changes, do not make any
   of them:
   - Replace the scan.
   - Add a second scan beside it.
   - Move the scan to the form below.
2. Ask the user which scanner to use. Do not choose for them. Say that the scan runs on each pull
   request and on each push to the default branch. Say also that it uses the CI time of the project.
   The scanners differ in what they report:

   | | betterleaks | gitleaks | trufflehog |
   | --- | --- | --- | --- |
   | A quoted word after a name such as `$password`, as in `$password = 'qwerty'` | Reported | Not reported | Not reported |
   | A quoted random value after a name such as `$password` | Reported | Reported for some values and not for others | Not reported |
   | `$password = [System.Security.SecureString]::new()` | Reported without the installed configuration | Not reported | Not reported |
   | A key in the form of a known service | Reported | Reported | Reported |
   | How to omit one finding | The SHA-256 of the value in `.betterleaksignore`, which omits the value in every place | Fingerprint of the place in `.gitleaksignore` | Fingerprint of the place in `.trufflehogignore`, which the scan script reads |

3. Install the scan with the installer of the standards repository. Use a clone of that repository at the
   reference that the sync workflow of the project names (`STANDARDS_REPO` and `STANDARDS_REF`). Take
   the agents of the project from `STANDARDS_AGENTS` in that workflow.

   A project can have no sync workflow, or a workflow that does not name a value, as one from before
   version 2.0. Then use `main` for the reference. For the agents, ask the user. In the question,
   name each agent whose files of the standards the project has: `.github/skills/powershell-*` for
   Copilot, `.claude/rules/powershell-standards` for Claude Code, and `.agents/skills/powershell-*`
   for Codex.

   Pass the path of the project, the agents, and the scanner that the user chose. Here, the agents
   are Copilot and Claude Code, and the scanner is gitleaks:

   ```powershell
   $agents = 'Copilot', 'ClaudeCode'
   ./Tools/Install-CopilotStandards.ps1 -ProjectPath '../MyModule' -Agent $agents -IncludeCredentialScan gitleaks
   ```

   Do not run the installer without `-Agent`. It then writes the files of all three agents. With
   fewer agents than the earlier installation had, it removes the files of the others.

   The installer writes these files:
   - `.github/scripts/Invoke-CredentialScan.ps1`. This script belongs to the standards, and later
     updates replace it.
   - `.github/workflows/credential-scan.yml`. It scans each push to `main`. When the default branch
     of the project has another name, set that name under `branches`.
   - The configuration of the scanner, in the root of the project.

   The workflow and the configuration belong to the project. The installer does not replace one that is
   already there.
4. Some projects have one workflow that their release also runs. In such a project, do these steps, so
   that a release cannot go out without the scan:
   1. Move the job from `credential-scan.yml` into that workflow, with its three `env` values.
   2. Remove the separate file.
   3. Read the `on:` triggers of that workflow, because they now decide when the scan runs. Make sure
      that it runs for a pull request and for a push to the default branch.

   Keep `fetch-depth: 0`. The script refuses a clone that does not have the whole history.
5. Say these things to the user:
   - These files decide what the scan reports: the ignore file, the configuration, the scan script, and
     the workflow.
   - A pull request runs its own copies of them.
   - A change can thus make the scan omit the finding that the change adds.

   Then follow the section "A review for changes to the scan" below.
6. Run the scan. On a computer that permits the scanner to run, use this command, here for gitleaks:

   ```powershell
   ./.github/scripts/Invoke-CredentialScan.ps1 -Scanner gitleaks
   ```

   The script downloads the scanner. An application control policy can refuse to start a downloaded
   program. Do not look for a way around the policy. Read the result of the workflow instead:
   - Read the `on:` triggers of the workflow that has the job. They decide what starts a run.
   - The installed workflow runs for a pull request. There, a push of a branch that is not the
     default branch starts no run.
   - When a push of the branch starts a run, push the branch. In the installed workflow, it does so
     when a pull request is open for the branch.
   - Otherwise, ask the user before you open a pull request.
7. Read each finding, as the section "Reading a finding" says, until the scan passes. Then report.

## A review for changes to the scan

When the project has more than one maintainer, offer to require a review for the files of step 5
(CIC-23). The review needs entries in the CODEOWNERS file of the project, here for gitleaks:

```text
/.gitleaks.toml @owner
/.gitleaksignore @owner
/.github/scripts/Invoke-CredentialScan.ps1 @owner
/.github/workflows/credential-scan.yml @owner
```

When step 4 moved the job, the last entry names the workflow that has the job. An entry for a file
that does not exist protects nothing.

Put the entries after the other lines, because the last pattern that matches a file decides. Say
that the entries require nothing until the branch rule "Require review from Code Owners" is on.
Unless the user asks, do not enable that rule.

When the project has one maintainer, say that no such rule binds the author of a change. The check
to read is then the warning "Omitted from this scan". Each run that completes writes it.

## Reading a finding

The scan reports a place and never a value. For each finding, it gives the rule, the file, the line,
and a fingerprint. For a finding in the history, it also gives the commit. Look at the place itself.
For the history, use `git show <commit>:<file>`.

The file scan does not report the files of a worktree of the repository that is inside its folder,
such as one under `.claude/worktrees/`. The history scan reads the branch of that worktree, and the
"Omitted from this scan" warning names the folder. A file of the worktree that is in no commit is
thus in no scan. The file scan still reports the files of a clone or a submodule inside the folder.

Two worktrees stay in the file scan. One has no branch, and no branch and no tag has its commit.
The other is a worktree whose folder was deleted, which git lists until `git worktree prune` runs.
The checkout nearest to a file decides. Thus each of these, and a clone or a submodule, stays in the
file scan also inside a worktree that is left out.

The fingerprint is the line that the ignore file takes:

- For gitleaks and trufflehog, it names the place.
- For betterleaks, it is the SHA-256 of the value, on a line with nothing else. It omits that value in
  every file, in every commit, and under every rule. Thus add it to `.betterleaksignore` only for a
  value that is a credential nowhere.

First decide if the value is a real credential. Its form does not show that: a real key and a random
value in a test look the same. A value is a placeholder only when its place shows that. There, a test
or a sample makes the value, and nothing sends it to a real service. Do not send the value to a service
to find out. When you are not sure, ask the user, and treat the finding as a real credential until the
user answers.

What to do depends on what the finding is:

- **A real credential.** Tell the user at once, and say these things:
  - They must revoke it at the service that issued it, before they do anything else.
  - Its removal from the file does not remove it from the history. Each person who can read the
    repository can read it there.

  Add the fingerprint to the ignore file only after the credential is revoked. Say so in a comment. The
  user decides whether to rewrite the history. The rewrite is not a step of this skill.
- **A placeholder in a file**, such as a password in a test or a sample. Prefer to change the value, so
  that the scanner no longer reports it. Build the value at run time, or use a value that does not have
  the form of a credential.
- **A placeholder in the history.** A commit does not change, so you cannot change the value there. Add
  the fingerprint of the finding to the ignore file, under a comment that says what the value is.
- **A form that is never a credential**, reported in many places. Add an exception to the configuration
  of the scanner:
  - For gitleaks, add an `[[allowlists]]` entry that names the rule and the form. gitleaks refuses a
    configuration that names a rule that it does not have.
  - For betterleaks, add the form to the `filter` expression, under the condition for its rule. The
    installed configuration does this for `generic-password`. Check the file with
    `betterleaks config check --config .betterleaks.toml`.
  - For trufflehog, an exception omits each file whose path matches. Add a regular expression for a path
    to `.trufflehog-exclude.txt` only when nothing in that path can be a credential.

Do not add a marker in a comment on the line, such as `gitleaks:allow`, `betterleaks:allow`, or
`trufflehog:ignore`. This scan reports a line that has one. The script runs each scanner with the option
that reports such a line, because no count of the scan includes a marker. To omit a value, use the ignore
file or the configuration.

Each exception in the ignore file or the configuration stands for a finding that was read. You MUST NOT
add one only to make the scan pass. You MUST NOT do any of these for that purpose either:

- Disable a rule with `disabledRules`.
- Replace a rule with a rule of the same name.
- Filter the findings of a rule.

Such a setting does not hide a finding. The scan runs again without the configuration, and its warning
counts each place that the configuration omits.

Before you commit the exceptions, show the list of them to the user. The user decides what the scan omits.

To change the scanner later, do these steps:

1. Change the three `env` values of the workflow:
   - The name of the scanner.
   - Its version.
   - The SHA-256 of the archive for the runner, from the checksum file of that release.
2. Add the configuration of the new scanner.

To change the version, change the version and the hash together. Then read what the new version reports,
because its built-in rules belong to it. The script supports betterleaks 2.x, gitleaks 8.x, and
trufflehog 3.x.

## Moving a project from betterleaks 1 to betterleaks 2

The scan script runs one major version of betterleaks. An update of the standards can replace the script
while the workflow of the project still names betterleaks 1. The scan then fails with
`has another major version`. betterleaks 2 accepts neither the configuration nor the ignore file of
betterleaks 1. Thus change the three together, in one pull request:

1. In `.github/workflows/credential-scan.yml`, or in the workflow that has the job (step 4), set
   these two values:
   - `SCANNER_VERSION`, to the version that the scan script has for betterleaks.
   - `SCANNER_SHA256`, to the hash that the script has for the runner, which is `linux_x64` for
     `ubuntu-latest`.
2. Replace `.betterleaks.toml`:
   - When the file is still the one that the standards installed, replace it with
     `Templates/CredentialScan/betterleaks.toml` of the standards repository.
   - When the project added an exception as `[[allowlists]]`, write it as a condition of the `filter`
     expression. When the exception omits a whole path, use `prefilter` in place of `filter`.
     betterleaks 2 ends with an error for `[[allowlists]]`.
3. Write `.betterleaksignore` again. A line of betterleaks 1 named a place, and the scan fails for such
   a line. Do these steps:
   1. Remove the lines, and keep the comments.
   2. Run the scan.
   3. Read each finding that it reports, as the section above says.
   4. Add the fingerprint of the finding under the comment that says what the value is.

   One line now covers a value in every place, so the file becomes shorter.
4. Read the "Omitted from this scan" warning of the last run. Compare the count with the one before the
   change. betterleaks 2 also reads what a merge commit added. Thus the scan of the history can report a
   value that the earlier version did not report.

## Report

When the scan found a real credential, say so first. Then say these things:

- Which scanner the user chose.
- Which files you added or changed.
- That the files of step 5 decide what the scan reports, and that a pull request runs its own copies
  of them. Say that a change can thus omit the finding that it adds. Say also what the user decided
  about a review for changes to those files. For a project with one maintainer, say that the
  warning below is the check to read.
- Each finding of the first run, with its place. Say what was done about it: revoked, changed, or
  omitted. Give the reason.
- The "Omitted from this scan" warning of the last run, as a quote. It shows the user how much the scan
  does not report.
- Whether the scan ran on this computer or only in the workflow, and what its last run reported.
