# Contributing

Issues and pull requests are welcome.

## Before you start

- **A standard is wrong or out of date:** an issue about that is the most useful issue for this
  repository. Name the rule ID or the file, and say what the text must say. Link the source, such as
  the documentation of PowerShell, Pester, PlatyPS, VS Code, Claude Code, or Codex. Several files
  record the date when their facts were checked. A newer source takes precedence over them.
- **Generated code breaks a standard:** include these three things:
  - The prompt or the skill that you used.
  - The agent that ran it (GitHub Copilot, Claude Code, or Codex).
  - The code that the agent wrote.
- **A change:** when the change is more than a fix, open an issue first. The form of the change can
  then be agreed before the work starts. Each change here goes to each consuming repository on its
  next sync.

## How the repository is laid out

The rules exist in one place, under `standards/`. `Tools/Build-AgentInstructions.ps1` generates from
them each file that the agents read.

| Path | Role | Installed into consuming repositories |
| --- | --- | --- |
| `standards/` | Sources: the core, one rule file for each topic, the skills, the tested templates | No |
| `.github/copilot-instructions.md`, `.github/instructions/powershell-*.instructions.md` | Generated: the rules as GitHub Copilot reads them | Yes |
| `.github/instructions/pester-supporting-docs/` | Pester guides, written by hand, that the rules refer to | Yes |
| `.github/instructions/powershell-evidence/` | Written by hand: the measurements behind the notes, one file for a rule file. No agent loads them automatically | Yes |
| `.claude/rules/powershell-standards/` | Generated: one Claude Code rule for each instruction file, which the rule imports | Yes |
| `AGENTS.md` | Generated: refers Codex to the core | Yes |
| `.github/skills/`, `.claude/skills/`, `.agents/skills/` | Generated: each skill, with the tested files that it includes | Yes |
| `powershell-standards/Examples/` | Worked examples that pass every check | No |
| `Documentation/` | The writing profile and the anti-pattern example | No |
| `Templates/`, `Tools/` | Templates and tools | No |

`CLAUDE.md` has the same working notes for Claude Code sessions in this repository.

## The conventions that are easy to break

- **Edit the source, then build again.** Change the files under `standards/`. Run
  `./Tools/Build-AgentInstructions.ps1`. Then commit the sources and the generated files together. A
  test fails when they differ.
- **State each rule once, with an ID.** A rule is a bullet of the form `- **XXX-NN** text` in one
  rule file. The core lists rule IDs, and the generator copies their text.
- **Follow the writing profile.** New and changed text follows
  [the writing profile](Documentation/Writing/writing-profile.md), which is based on ASD-STE100. It
  has the limits for a sentence and a paragraph, and the glossary. Existing text changes in its own
  pull requests ([#142](https://github.com/fadwen/ai-powershell-standards/issues/142)). The gate
  counts what a script can find. See [The writing profile check](#the-writing-profile-check).
- **Test a claim before you write it.** A statement can be about the behavior of PowerShell, Pester,
  or a tool. Run such a statement on PowerShell 7.6 and Windows PowerShell 5.1 first. Say in the
  rule what was measured. Run a statement about PowerShell 7.7 on PowerShell 7.7 as well.
- **Name the condition that changes a result.** Run a measurement with strict mode off and on, and
  under the error preferences `Continue` and `Stop`. Record the value and the error, and not only
  that an object is there. When two runs differ, the text names the condition.
- **Test the installer and the examples on both editions.** `Tools/Install-CopilotStandards.ps1` and
  the code under `standards/examples` also support Windows PowerShell 5.1. The exception is
  `Invoke-FolderSizeReport.ps1`, which requires PowerShell 7.6. After a change to one of them or to
  its tests, run the tests on 5.1 too. [The checks](#the-checks) has the command. CI does so in jobs
  of their own, and the gate runs the tests on PowerShell 7 only.
- **Put a long measurement in an evidence file.** An agent loads a rule file with each matching
  file, so a note there has the conclusion and the cautions. A table of results, or the steps of a
  measurement, goes into an evidence file, under a heading with the rule ID. The evidence file is in
  `.github/instructions/powershell-evidence/` and has the name of the rule file. The rule file lists
  each ID that has evidence, and a test compares the list with the headings. When it is not clear if
  a text is evidence, keep it in the note.
- **Keep samples honest.** Each PowerShell sample must parse, pass the layout rules of
  `PSScriptAnalyzerSettings.psd1`, and be ASCII. This is a requirement for the instruction files,
  the guides, and the skills. It is also a requirement for `README.md`, this file, and the README
  files under `Templates` and `powershell-standards`. The tests do not read the help Markdown under
  `docs`, which PlatyPS generates. The function template and the test template are real files with
  their own tests.
- **Link only to installed files.** A link from an instruction file or a guide must stay inside
  `.github/instructions/`. Otherwise, the link has no target in each consuming repository. Name
  other files by path. Link to the other parts of this repository with an absolute GitHub URL.
- **Keep the folders that earlier sync workflows copy.** A consuming repository that still runs an
  earlier `sync-copilot-standards.yml` copies `.github/instructions/`, `.github/prompts/`,
  `powershell-standards/`, `.claude/rules/powershell-standards/`, and
  `.claude/commands/powershell-standards/`. Its next sync fails when one of them is missing here.
  For that reason, two of them contain only a placeholder.
- **Do not correct the anti-pattern.** `Documentation/Anti-Patterns/Test-QualityGates.ps1` breaks
  the standards on purpose. `Templates/` has templates only, and is not in the coverage.

## The checks

The gate of a pull request runs one script. You can run the script locally and get the same result.
It needs PowerShell 7.6, PSScriptAnalyzer 1.25.0, and Pester 6.3.0:

```powershell
./Tools/Invoke-QualityGate.ps1
```

The script runs each test. The tests include the comparison of the generated files with their
sources, and the compliance check of the PowerShell of this repository. The script fails when
coverage is below 80 percent.

Some tests of the logging examples write a real log file, and also need PSFramework 1.15.479. Pester
skips them where PSFramework is not installed or cannot load, as under Windows Smart App Control. CI
runs them. Some tests of the credential scan download and run betterleaks, gitleaks, and trufflehog.
They run in CI as well. On your own computer, they run only when the environment variable
`CREDENTIAL_SCAN_INTEGRATION` is `1`.

On Windows, one more command runs the tests of the installer and of the examples on Windows
PowerShell 5.1. Start it in PowerShell 7. Windows PowerShell does not find a module that PowerShell 7
installed, so the command gives it the path of Pester in an environment variable. It does not find
PSFramework either, and Pester then skips the tests that need it. CI runs them.

```powershell
$pester = Get-Module -Name Pester -ListAvailable |
    Sort-Object -Property Version -Descending |
    Select-Object -First 1
$env:PESTER_MANIFEST = $pester.Path
$command = ('Import-Module -Name $env:PESTER_MANIFEST; ' +
    'Invoke-Pester -Path ./Tools/Tests/Install-CopilotStandards.Tests.ps1, ./standards/examples')
& powershell -NoProfile -ExecutionPolicy RemoteSigned -Command $command
```

A different command checks the Markdown:

```bash
markdownlint-cli2 "**/*.md" "!**/docs/*/*.md" "!.claude/worktrees"
```

The command uses `.markdownlint.json`, which limits a line to 120 columns.

The gate does not run the tests of a worktree or a clone inside the repository folder, because that
is a different checkout. A warning names the folder. The last pattern of the Markdown command omits
the worktrees that Claude Code makes. Add a pattern for a worktree that you keep in a different
place inside the folder.

CI runs the gate on Windows, Linux, and macOS. It runs the tests of the installer and the tests of
the examples on Windows PowerShell 5.1, in one job each. It also lints the Markdown, and scans the
repository for credentials. Five of the seven checks are required for `main`. A pull request cannot
merge until each of them passes, and the ruleset permits no bypass.

The gate on macOS is not required while GitHub has too few macOS runners. GitHub often cancels the
macOS job before the job starts. The run then shows as failed, but no test failed. Read the result
of the macOS job when it has one.

The tests of the examples on Windows PowerShell 5.1 are not required either. Correct a failure of
that job before the merge all the same.

The scan is `Tools/Invoke-CredentialScan.ps1`, the script that the repository ships. It runs in two
ways:

- With betterleaks, on each pull request and each push to `main`. This run is the required check
  "Credential scan".
- With trufflehog, one time each month.

Both runs read the history of each branch and each tag. Thus a branch that contains a reported value
fails the check of each pull request. The check fails until someone deletes the branch, or reads the
value and lists it in `.betterleaksignore`.

The monthly run belongs to no pull request. When it fails, it opens an issue with the title "The
monthly credential scan failed". The issue links to the run. While that issue is open, a failed run
adds a comment to it instead.

A finding names a place and never a value. Read a finding as the `powershell-credential-scan` skill
says:

- Revoke a real credential first.
- Add a fingerprint to `.betterleaksignore` or `.trufflehogignore` only for a value that you read
  and that is not a credential.
- Put the fingerprint under a comment that says what the value is.

A line of `.betterleaksignore` is the SHA-256 of a value. The scan then omits that value in each
place. A line of `.trufflehogignore` names one place.

### The writing profile check

The gate also compares the text of this repository with the writing profile.
`Tools/Test-WritingProfile.ps1` counts these findings in the Markdown sources and in comment-based
help:

- Sentences of more than 25 words, and paragraphs of more than six sentences.
- Semicolons, contractions, and Latin abbreviations.
- British spelling, and the words that the glossary rejects with each meaning.

The check also reads headings and table cells, but does not count their length. It reads
comment-based help as Markdown, without the code of the examples. In the other comments of PowerShell
files, it counts only the contractions, the abbreviations, the spelling, and the rejected words.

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

Branches, commit messages, and the titles and bodies of pull requests follow
[powershell-pull-requests.instructions.md](.github/instructions/powershell-pull-requests.instructions.md).
The standards give the same conventions to each consuming repository. In short, a pull request has
these things:

- A `<type>/<description>` branch from an up-to-date default branch.
- A title in the form of Conventional Commits.
- One concern.
- A Verification section that reports each check with its real result.

A change to `Templates/Workflows/sync-copilot-standards.yml` does not go to the consuming
repositories by itself, because the sync never changes the workflows of a consuming repository. The
owner of each consuming repository updates the copy there.
