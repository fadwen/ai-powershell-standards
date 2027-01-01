---
name: powershell-review
description: Review PowerShell code against this repository's PowerShell standards and report findings by rule ID. Use when asked to review, validate, analyze, or check PowerShell code for quality or standards compliance.
---

# Review PowerShell code against the standards

Unless they are already loaded, read these files first:

- The core rules, in `.github/copilot-instructions.md`, or in `AGENTS.md` when the repository has no
  such file.
- The topic files that the core lists for the kind of file under review.

Each rule has an ID, such as `ERR-10`. Cite it.

## Steps

1. Find the target version in the `#requires` lines and the module manifest. Judge the code against
   that version, not against the newest one.
2. When you can, run the tools first: PSScriptAnalyzer and the existing tests. When
   `./PSScriptAnalyzerSettings.psd1` exists, pass it to PSScriptAnalyzer with `-Settings`. When you
   review a folder, pass `-Recurse`. Without it, PSScriptAnalyzer reads only the files directly in
   that folder. Name the folder itself in `-Path`, not a pattern such as `*.ps1`. Include what the
   tools report.
3. Read the code for what the tools cannot see, in this order:
   1. Correctness: logic errors, failure paths that nothing handles, and wrong assumptions about the
      output of a command. Then use the section "Lookups and removals" below.
   2. Error handling: the ERR rules. Look in particular for `throw` in advanced functions, a missing
      `-ErrorAction Stop` inside `try`, and empty or silent `catch` blocks.
   3. Security: the SEC rules.
   4. Functions and output: the FUN rules.
   5. Version fit: the VER rules.
   6. Help and style: the DOC and STY rules.
4. Check each finding before you report it. Read the code around it. When the behavior of that code is in
   doubt, run a small test. A review of a change is about the code that the change touched. In other
   code, report a departure from a rule only when it is a defect.
5. A comment of the form `# Exception to ERR-11: reason` records a decision of the project (DOC-22).
   Treat such a comment in this way:
   - Do not report the code under it as a finding of that rule.
   - When its reason is missing or no longer agrees with the code, report the comment.
   - A comment that names a security rule (SEC) excuses nothing. Report the finding and the comment.
   - Do not propose such a comment as the correction of a finding.

   Read the `Justification` of a `SuppressMessageAttribute` in the same way (DOC-23, STY-09). Report an
   attribute that has none. Also report one whose reason is missing, truncated, or no longer true.

## Lookups and removals

Each of these is a finding:

- A lookup whose error is discarded and whose result decides something (STY-52).
- A listing with `-Filter` or a wildcard path whose result decides something. This is also true under
  `-ErrorAction Stop` (STY-52).
- A check that covers less than the removal that it decides (STY-53).

Each of these forms discards the error:

- `-ErrorAction SilentlyContinue` or `Ignore`.
- `2>$null`.
- An `$ErrorActionPreference` of `SilentlyContinue` or `Ignore` in scope.
- A `catch` that returns an empty answer.

A result decides something in each of these cases:

- It guards a `Remove-*` or a `Set-*` call.
- It decides what the code keeps or reuses.
- It becomes a count or a state in a report.

## Report

Give these things for each finding:

- The file and the line.
- The rule ID, the word "defect", or both. For a finding of PSScriptAnalyzer that no rule of the
  standards covers, give the name of its rule.
- What is wrong.
- The corrected code.

A defect is code that gives a wrong result, or a failure path that nothing handles. A test that
fails is a defect.

Put each finding in one of two groups, under these headings. In each group, list the most serious
finding first.

- "Defects and requirements" has each defect, and each finding of a requirement. A requirement is a
  statement that says MUST or MUST NOT, or an instruction that has none of the keywords of the core.
  A finding of a rule that is also a defect is in this group.
- "Other findings" has each other finding. There, mark a finding of a statement that says SHOULD or
  SHOULD NOT. A project can depart from such a statement for a reason that it states. An instruction
  that starts with "Prefer" is such a statement too.

A statement that explains or permits, as "`+=` is fine" does in STY-22, is not an instruction. It has
no finding of its own.

A rule can have more than one statement. The group follows the statement that the code breaks, not
the other statements of the rule.

List the recorded exceptions with their reasons, apart from the findings.

State what you ran and what you did not check. When nothing is wrong, say so. Do not invent findings.
