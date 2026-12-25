# Contributing

Issues and pull requests are welcome.

## Before you start

- **A standard is wrong or out of date:** that is the most useful issue this repository can get.
  Say which rule ID or file, what it should say, and link the source, such as the PowerShell, Pester,
  PlatyPS, VS Code, Claude Code, or Codex documentation. Several files record the date their facts
  were checked; a newer source outranks them.
- **Generated code breaks a standard:** include the prompt or skill that was used, the tool that ran
  it (GitHub Copilot, Claude Code, or Codex), and the code it produced.
- **A change:** open an issue first if it is more than a fix, so the shape can be agreed before the
  work. Every change here reaches every consuming repository on its next sync.

## How the repository is laid out

The rules exist once, under `standards/`. `Tools/Build-AgentInstructions.ps1` generates everything
that the agents read from them.

| Path | Role | Installed into consumers |
| --- | --- | --- |
| `standards/` | Sources: the core, one rule file for each topic, the skills, the tested templates | No |
| `.github/copilot-instructions.md`, `.github/instructions/powershell-*.instructions.md` | Generated: the rules as GitHub Copilot reads them | Yes |
| `.github/instructions/pester-supporting-docs/` | Hand-written Pester guides that the rules point to | Yes |
| `.github/instructions/powershell-evidence/` | Hand-written: the measurements behind the notes, one file for a rule file. No agent loads them automatically | Yes |
| `.claude/rules/powershell-standards/` | Generated: one Claude Code rule for each instruction file, importing it | Yes |
| `AGENTS.md` | Generated: points Codex to the core | Yes |
| `.github/skills/`, `.claude/skills/`, `.agents/skills/` | Generated: each skill, with the tested files that it includes | Yes |
| `powershell-standards/Examples/` | Worked examples that pass every check | No |
| `Documentation/` | The writing profile and the anti-pattern example | No |
| `Templates/`, `Tools/` | Scaffolding and tooling | No |

`CLAUDE.md` holds the same working notes for Claude Code sessions in this repository.

## The conventions that are easy to break

- **Edit the source, then rebuild.** Change the files under `standards/`, run
  `./Tools/Build-AgentInstructions.ps1`, and commit the sources and the generated files together. A
  test fails when they differ.
- **State each rule once, with an ID.** A rule is a bullet of the form `- **XXX-NN** text` in one
  rule file. The core lists rule IDs, and the generator copies their text.
- **Follow the writing profile.** New and changed text follows
  [the writing profile](Documentation/Writing/writing-profile.md), which is based on ASD-STE100. It
  has the limits for a sentence and a paragraph, and the glossary. Existing text changes in its own
  pull requests ([#142](https://github.com/fadwen/ai-powershell-standards/issues/142)). The gate
  counts what a script can find. See [The writing profile check](#the-writing-profile-check).
- **Test a claim before writing it down.** Run a statement about how PowerShell, Pester, or a tool
  behaves on PowerShell 7.6 and Windows PowerShell 5.1 first, and say in the rule what was measured.
  Run a statement about PowerShell 7.7 on PowerShell 7.7 as well.
- **Put a long measurement in an evidence file.** An agent loads a rule file with each matching
  file, so a note there has the conclusion and the cautions. A table of results, or the steps of a
  measurement, goes into an evidence file, under a heading with the rule ID. The evidence file is in
  `.github/instructions/powershell-evidence/` and has the name of the rule file. The rule file lists
  each ID that has evidence, and a test compares the list with the headings. When it is not clear if
  a text is evidence, keep it in the note.
- **Keep samples honest.** Every PowerShell sample must parse, pass the layout rules of
  `PSScriptAnalyzerSettings.psd1`, and be ASCII. That holds for the instruction files, the guides,
  and the skills, and for `README.md`, this file, and the READMEs under `Templates` and
  `powershell-standards`. The help Markdown under `docs`, which PlatyPS generates, is not read. The
  function and test templates are real files with their own tests.
- **Link only to installed files.** A link from an instruction file or a guide must stay inside
  `.github/instructions/`, or it dangles in every consumer. Name other files by path, and link to
  the rest of this repository by absolute GitHub URL.
- **Keep the folders that earlier sync workflows copy.** A consuming repository that still runs an
  earlier `sync-copilot-standards.yml` copies `.github/instructions/`, `.github/prompts/`,
  `powershell-standards/`, `.claude/rules/powershell-standards/`, and
  `.claude/commands/powershell-standards/`. Its next sync fails when one of them is missing here,
  which is why two of them hold only a placeholder.
- **Leave the anti-pattern alone.** `Documentation/Anti-Patterns/Test-QualityGates.ps1` breaks the
  standards on purpose. `Templates/` is scaffolding and stays out of coverage.

## The checks

The pull request gate runs one script, and it can be run locally to get the same answer. It needs
PowerShell 7.6, PSScriptAnalyzer 1.25.0, and Pester 6.3.0:

```powershell
./Tools/Invoke-QualityGate.ps1
```

It runs every test, including the comparison of the generated files with their sources and the
compliance check of this repository's own PowerShell, and fails below 80 percent coverage. The
tests of the logging examples that write a real log file also need PSFramework 1.15.479. They are
skipped where it is not installed or is not allowed to load, as under Windows Smart App Control,
and CI runs them. The tests of the credential scan that download and run betterleaks, gitleaks, and
trufflehog run in CI as well. On your own computer they run only when the environment variable
`CREDENTIAL_SCAN_INTEGRATION` is `1`. Markdown is checked separately:

```bash
markdownlint-cli2 "**/*.md" "!**/docs/*/*.md" "!.claude/worktrees"
```

The command uses `.markdownlint.json`, which limits a line to 120 columns.

The gate does not run the tests of a worktree or a clone inside the repository folder, because that
is another checkout, and a warning names the folder. The last pattern of the Markdown command does
the same for the worktrees that Claude Code makes. Add a pattern for a worktree that you keep in
another place inside the folder.

CI runs the gate on Windows, Linux, and macOS, lints the Markdown, and scans the repository for
credentials. Four of the five checks are required for `main`: a pull request cannot be merged
until each of them has passed, and the ruleset lets no one bypass that. The gate on macOS is not
required while GitHub's macOS runners are short: its job is often cancelled before it starts, and
the run is then shown as failed though no test failed. Read its result when it has one.

The scan is the script that the repository ships, `Tools/Invoke-CredentialScan.ps1`: with
betterleaks on every pull request and every push to `main`, which is the required check "Credential
scan", and with trufflehog once a month. Both read the history of every branch and tag, so a branch
that holds a reported value fails the check of every pull request until the branch is deleted or the
value is read and listed in `.betterleaksignore`. The monthly run belongs to no pull request. When it
fails, it opens an issue with the title "The monthly credential scan failed" that links to the run,
or adds a comment to that issue while it is open. A finding names a place and never a value. Read
it as the `powershell-credential-scan` skill says: a real credential is revoked first, and a
fingerprint goes into `.betterleaksignore` or `.trufflehogignore` only for a value that was read
and is not a credential, under a comment that says what it is. A line of `.betterleaksignore` is
the SHA-256 of the value and leaves it out in every place, and a line of `.trufflehogignore` names
one place.

### The writing profile check

The gate also compares the text of this repository with the writing profile.
`Tools/Test-WritingProfile.ps1` counts these findings in the Markdown sources:

- Sentences of more than 25 words, and paragraphs of more than six sentences.
- Semicolons, contractions, and Latin abbreviations.
- British spelling, and the words that the glossary rejects with each meaning.

The check also reads headings and table cells, but does not count their length. In the comments of
PowerShell files, it counts only the contractions, the abbreviations, the spelling, and the rejected
words.

`Tools/WritingProfileBaseline.psd1` has the permitted count for each file. The gate fails when a count
is higher than the baseline, and names the lines. It also fails when a count is lower, because the
baseline must always state the truth. After you correct a text, lower the baseline:

```powershell
./Tools/Update-WritingProfileBaseline.ps1
```

A release makes the counts of `CHANGELOG.md` lower too, because the check does not read the entries
of a released version. The script does not raise a count. When you move a text to a different file,
change the two counts by hand. This command lists the findings of one file, with the line of each:

```powershell
./Tools/Test-WritingProfile.ps1 -PassThru | Where-Object -Property File -EQ -Value 'README.md'
```

The check does not find each departure from the profile. The active voice, the tenses, one topic for
each paragraph, and the limit of 20 words for an instruction need a reader.

## Pull requests

Branches, commit messages, PR titles, and PR bodies follow
[powershell-pull-requests.instructions.md](.github/instructions/powershell-pull-requests.instructions.md),
the same conventions the standards give every consuming repository. In short: a
`<type>/<description>` branch from an up-to-date default branch, a Conventional Commits title, one
concern per pull request, and a Verification section that reports the checks as they came out.

A change to `Templates/Workflows/sync-copilot-standards.yml` does not reach consumers by itself,
because the sync never touches a consumer's workflows. Each consumer needs its own copy updated.
