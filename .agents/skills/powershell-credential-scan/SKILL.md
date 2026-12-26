---
name: powershell-credential-scan
description: Add a credential scan to the CI of a PowerShell project with betterleaks, gitleaks, or trufflehog, and deal with what it reports. Use when asked to add, set up, or repair secret scanning, credential scanning, or leak detection, or to handle the findings of such a scan.
---

# Add a credential scan

A credential that was committed stays in the repository after the commit that removes it. This
skill adds a scan of the history and the files to the project's CI (CIC-23), with the scanner that
the user chooses, and deals with what the first run reports.

Read these first, unless they are already loaded:

- `.github/copilot-instructions.md`, or `AGENTS.md` if the repository has no such file
- `.github/instructions/powershell-cicd.instructions.md`
- `.github/instructions/powershell-security.instructions.md`

Every statement about a scanner below was measured with betterleaks 2.0.3, gitleaks 8.30.1, and
trufflehog 3.100.1 on Linux, macOS, and Windows.

## Steps

1. Look for a scan that the project already has: a workflow job or a hook that runs betterleaks,
   gitleaks, trufflehog, or another scanner, and files such as `.betterleaks.toml`,
   `.gitleaks.toml`, and `.gitleaksignore`. A scan that works is left as it is. Do not replace it,
   add a second one beside it, or move it to the form below unless the user asks for that.
2. Ask the user which scanner to use, and say that the scan runs on every pull request and every
   push to the default branch, which uses the project's CI time. Do not choose for them. The
   three differ in what they report:

   | | betterleaks | gitleaks | trufflehog |
   | --- | --- | --- | --- |
   | A quoted word after such a name, as in `$password = 'qwerty'` | Reported | Not reported | Not reported |
   | A quoted random value after such a name | Reported | Reported for some values and not for others | Not reported |
   | `$password = [System.Security.SecureString]::new()` | Reported without the installed configuration | Not reported | Not reported |
   | A key in the form of a known service | Reported | Reported | Reported |
   | Leaving out one finding | The SHA-256 of the value in `.betterleaksignore`, which leaves the value out in every place | Fingerprint of the place in `.gitleaksignore` | Fingerprint of the place in `.trufflehogignore`, which the scan script reads |

3. Install the scan with the installer of the standards repository, from a clone at the reference
   that the project's sync workflow names (`STANDARDS_REPO` and `STANDARDS_REF`), or `main`. Give
   the path of the project and the scanner that the user chose, here gitleaks:

   ```powershell
   ./Tools/Install-CopilotStandards.ps1 -ProjectPath '../MyModule' -IncludeCredentialScan gitleaks
   ```

   It writes `.github/scripts/Invoke-CredentialScan.ps1`, `.github/workflows/credential-scan.yml`,
   and the configuration of the scanner in the root of the project. The script belongs to the
   standards and later updates replace it. The workflow and the configuration belong to the
   project, and a file that is already there is not replaced.
4. When the project has one workflow that its release also runs, move the job from
   `credential-scan.yml` into that workflow with its three `env` values and remove the separate
   file, so that a release cannot go out past the scan. Keep `fetch-depth: 0`: the script refuses
   a clone that does not hold the whole history.
5. Say that the ignore file, the configuration, the scan script, and the workflow decide what the
   scan reports, and that a pull request runs its own copies of them, so a change can leave out
   the finding that it adds. When the project has more than one maintainer, offer to require a
   review for those paths (CIC-23) with entries in its CODEOWNERS file, here for gitleaks:

   ```text
   /.gitleaks.toml @owner
   /.gitleaksignore @owner
   /.github/scripts/Invoke-CredentialScan.ps1 @owner
   /.github/workflows/credential-scan.yml @owner
   ```

   Put them after the other lines, because the last pattern that matches a file decides, and say
   that the entries require nothing until the branch rule "Require review from Code Owners" is
   on. Do not turn that rule on unasked. When the project has one maintainer, say that no such
   rule binds the author of a change. Then the check to read is the warning "Left out of this
   scan", which each run that completes writes.
6. Run the scan. On a computer where the scanner may run:

   ```powershell
   ./.github/scripts/Invoke-CredentialScan.ps1 -Scanner gitleaks
   ```

   The script downloads the scanner, and an application control policy can refuse to start a
   downloaded program. Do not look for a way around the policy: push the branch and read the
   result of the workflow instead.
7. Read every finding, as the next section says, until the scan passes. Then report.

## Reading a finding

The scan reports a place, never a value: the rule, the file, the line, the commit for a finding in
the history, and a fingerprint. Look at the place itself, with `git show <commit>:<file>` for the
history. The fingerprint is the line that the ignore file takes. For gitleaks and trufflehog it
names the place. For betterleaks it is the SHA-256 of the value, on a line with nothing else, and
it leaves that value out in every file, in every commit, and under every rule. It therefore goes
into `.betterleaksignore` only for a value that is a credential nowhere.

- **A real credential.** Tell the user at once, and that it has to be revoked at the service that
  issued it before anything else. Removing it from the file does not remove it from the history,
  and everyone who can read the repository can read it there. Only after it is revoked does its
  fingerprint go into the ignore file, with a comment that says so. Rewriting the history is the
  user's decision, not a step of this skill.
- **A placeholder in a file**, such as a password in a test or a sample. Prefer changing the value
  so that the scanner no longer reports it: build it at run time, or use a value that is not in
  the form of a credential.
- **A placeholder in the history.** A commit does not change, so the value cannot be changed
  there. Its fingerprint goes into the ignore file, under a comment that says what it is.
- **A form that is never a credential**, reported in many places. For gitleaks, add an
  `[[allowlists]]` entry to the configuration that names the rule and the form. gitleaks refuses
  a configuration that names a rule which it does not have. For betterleaks, add the form to the
  `filter` expression of the configuration, under the test for its rule, as the installed
  configuration does for `generic-password`, and check the file with
  `betterleaks config check --config .betterleaks.toml`. For trufflehog, leave a path out in
  `.trufflehog-exclude.txt` only when nothing in that path can be a credential.

A marker in a comment on the line, such as `gitleaks:allow`, `betterleaks:allow`, or
`trufflehog:ignore`, leaves nothing out of this scan: the script runs each scanner with the option
that reports such a line, because a marker is in no count. Do not add one. A value is left out in
the ignore file or in the configuration.

An entry in an ignore file or an exception in a configuration MUST NOT be added to make the scan
pass. Each one is a finding that was read. A rule MUST NOT be switched off with `disabledRules`,
replaced by a rule of the same name, or filtered for that either: the scan runs again without the
configuration, and its warning counts every place that the configuration leaves out. Show the
user the list before it is committed: the user decides what is left out.

To change the scanner later, change the three `env` values of the workflow to the name, the
version, and the SHA-256 of the archive for the runner, as the checksum file of that release gives
it, and add the configuration of the new scanner. To change the version, change the version and
the hash together and read what the new version reports: its built-in rules belong to it. The
script supports betterleaks 2.x, gitleaks 8.x, and trufflehog 3.x.

## Moving a project from betterleaks 1 to betterleaks 2

The scan script runs one major version of betterleaks. Once an update of the standards has
replaced it, the scan of a project whose workflow still names betterleaks 1 fails with
`has another major version`. betterleaks 2 takes neither the configuration nor the ignore file
of betterleaks 1, so the three change together, in one pull request:

1. In `.github/workflows/credential-scan.yml`, set `SCANNER_VERSION` and `SCANNER_SHA256` to the
   version that the scan script holds for betterleaks and to the hash that it holds for the
   runner, `linux_x64` for `ubuntu-latest`.
2. Replace `.betterleaks.toml`. A file that is still the one the standards installed is replaced
   by `Templates/CredentialScan/betterleaks.toml` of the standards repository. An exception that
   the project added as `[[allowlists]]` becomes a condition of the `filter` expression, or of
   `prefilter` when it leaves out a whole path. betterleaks 2 ends with an error for
   `[[allowlists]]`.
3. Write `.betterleaksignore` again. A line of betterleaks 1 named a place, and the scan fails
   for such a line. Remove the lines, keep the comments, and run the scan. Read each finding
   that it reports, as the section above says, and add its fingerprint under the comment that
   says what the value is. One line now covers a value in every place, so the file gets
   shorter.
4. Read the "Left out of this scan" warning of the last run, and compare the count with the one
   before the change. betterleaks 2 also reads what a merge commit added, so the history scan
   can report a value that the earlier version did not.

## Report

Say which scanner the user chose and which files were added or changed. List every finding of the
first run with its place and what was done about it: revoked, changed, or left out, with the
reason. Quote the "Left out of this scan" warning of the last run, so that the user sees how much
the scan does not report. Say whether the scan was run on this computer or only in the workflow, and what its last
run reported. If a real credential was found, say so first.
