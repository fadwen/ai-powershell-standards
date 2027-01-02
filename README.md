# AI PowerShell Standards

[![LinkedIn](https://img.shields.io/badge/LinkedIn-Jeffrey_Stuhr-0077B5?style=flat-square&logo=linkedin)](https://www.linkedin.com/in/jeffrey-stuhr-034214aa/)
[![BlueSky](https://img.shields.io/badge/dynamic/json?url=https%3A%2F%2Fpublic.api.bsky.app%2Fxrpc%2Fapp.bsky.actor.getProfile%2F%3Factor%3Dtechbyjeff.net&query=%24.followersCount&style=social&logo=bluesky&label=Follow%20on%20BSky)](https://bsky.app/profile/techbyjeff.net)
[![Blog](https://img.shields.io/badge/Read_My_Blog-TechbyJeff-lightgrey?style=flat-square&logo=ghost)](https://techbyjeff.net)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)
[![Quality gates](https://github.com/fadwen/ai-powershell-standards/actions/workflows/quality-gates-pr.yml/badge.svg)](https://github.com/fadwen/ai-powershell-standards/actions/workflows/quality-gates-pr.yml)
[![PowerShell](https://img.shields.io/badge/PowerShell-7.6_LTS-blue.svg)](https://github.com/PowerShell/PowerShell)
[![GitHub Copilot](https://img.shields.io/badge/GitHub%20Copilot-Optimized-green.svg)](https://github.com/features/copilot)
[![Claude Code](https://img.shields.io/badge/Claude%20Code-Ready-blue.svg)](https://code.claude.com/docs/en/memory)
[![Codex](https://img.shields.io/badge/Codex-Ready-lightgrey.svg)](AGENTS.md)

These are PowerShell coding standards for AI coding agents. The repository has one set of rules. A
script generates from these rules the files that GitHub Copilot, Claude Code, and Codex each read.
Thus all three agents write and review PowerShell the same way.

The rules target PowerShell 7.6 (LTS), Pester 6, and Microsoft.PowerShell.PlatyPS 1.x. Windows
PowerShell 5.1 is a compatibility target that a project can choose. The statements in the rules
about the behavior of PowerShell and Pester were measured. Each statement names the releases that it
was run on. The [version rules](.github/instructions/powershell-version.instructions.md) have this
information:

- The support lifecycle.
- The features that differ between versions.
- The changes in behavior.
- The version of each tool that the statements were last measured on.

## What is in it

| Part | What it is |
| --- | --- |
| Core rules | A short file that every agent always loads: how to apply the rules, the rules that matter in almost every file, and a function template that is tested code. |
| Topic rules | Twelve files, each loaded when an agent works on a matching file: style, functions, error handling, security, help, versions, modules, Pester, PlatyPS, CI, README files, and pull requests. |
| Skills | Eleven procedures for common tasks, such as writing a function with its tests or reviewing code. |
| Pester guides | [Thirteen longer reference guides](.github/instructions/pester-supporting-docs/) that the Pester rules refer to. |
| Evidence | [The measurements behind the notes](.github/instructions/powershell-evidence/) of the rules, for a reader who checks or disputes a statement. No agent loads them automatically. |
| Templates | A module to copy that has working code and tests, two reference layouts, a workflow that keeps a project's copy of the standards up to date, and the workflow and scanner configurations of the [credential scan](#scan-for-credentials). |
| Worked examples | A function, a module with compiled help, and their tests, all passing every check. |
| Analyzer settings | A PSScriptAnalyzer settings file that checks the layout rules. |
| Tools | An installer, a script that checks code against the rules, the generator, the quality gate, the credential scan that the installer can add to a project, and a check for newer releases of the pinned modules and tools. |

Each rule has an ID, such as `ERR-10`. Each rule is a requirement (MUST, MUST NOT), a default
(SHOULD, SHOULD NOT), or a permission (MAY). A reader can check each rule against the code. Each
topic file gives the reason and an example for the rules that need one.

The numbers are not consecutive, and a gap does not mean that a rule is missing. The core rules are
a selection from the topic files. Each rule keeps the ID that it has there, so the core lists STY-02
and STY-03 and then STY-06. Most topic files also start each section at a new ten. For example, the
style rules are STY-10 to STY-16 for naming, and STY-20 to STY-24 for comparisons and strings. Thus
there is no STY-17.

## Requirements

- To install into a project: PowerShell 7.6, or Windows PowerShell 5.1.
- To work on this repository: PowerShell 7.6, PSScriptAnalyzer 1.25.0, and Pester 6.3.0.

## Quick start

Choose the row that fits your situation:

| Starting from | Do this |
| --- | --- |
| A PowerShell project that already exists | [Install the standards into it](#install-in-a-project) |
| Nothing yet, and a module to write | [Start a new module from the template](#start-a-new-module-from-the-template) |
| A team that wants its own edition of the rules | [Use this repository as a template](#use-this-repository-as-a-template) |

You do not need to configure anything afterwards. Open the project in your editor. Then ask for
PowerShell. [Each agent loads the rules by itself](#how-each-agent-loads-the-rules).

## Install in a project

```powershell
git clone https://github.com/fadwen/ai-powershell-standards.git
./ai-powershell-standards/Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule'
```

The command installs the files for all three agents, and writes one row for each file. For the
command above, it writes 80 rows in a project that has none of the files. The parameters below
change that number. `-Agent` installs fewer files, and each `-Include` parameter adds its own files.
This is the start and the end of the table:

```text
Path                                                      Status
----                                                      ------
.github/instructions/powershell-style.instructions.md     Installed
.github/instructions/powershell-functions.instructions.md Installed
...
.agents/skills/powershell-writing/SKILL.md                Installed
.github/powershell-attribution.md                         Installed
```

To update the files, run the command again at any time. The status of a file that is already current
is `Unchanged`. The status of a file that the standards changed after the last run is `Updated`.
Each row is an object with `Path` and `Status`. Thus this command shows only what a run changed:

```powershell
./ai-powershell-standards/Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule' |
    Where-Object -Property Status -NE -Value 'Unchanged'
```

To see first what a run changes, add `-WhatIf`.

| Parameter | Effect |
| --- | --- |
| `-Agent Copilot, ClaudeCode, Codex` | Installs only for the agents named. The default is all three, also on a later run. |
| `-IncludeAnalyzerSettings` | Also installs `PSScriptAnalyzerSettings.psd1`. In an existing project this can report many layout findings. |
| `-IncludeSyncWorkflow` | Also installs a scheduled workflow that keeps the files up to date. |
| `-IncludeCredentialScan betterleaks`, `gitleaks`, or `trufflehog` | Also installs a credential scan with that scanner: a script, a workflow that runs it, and a configuration. Without the parameter, the installer installs no part of the scan, because the workflow uses the CI time of the project. See [Scan for credentials](#scan-for-credentials). |
| `-RemoveLegacyFiles` | Removes the files that versions before 2.0 installed or mirrored. |
| `-Owner` | The GitHub owner whose attribution profile is the first content of `.github/powershell-attribution.md`. The default is the owner of the `origin` remote. |
| `-Force` | Replaces an `AGENTS.md` or `.github/copilot-instructions.md` that the project wrote itself. |

What each agent receives:

| Agent | Core rules | Topic rules | Skills |
| --- | --- | --- | --- |
| GitHub Copilot | `.github/copilot-instructions.md` | `.github/instructions/powershell-*.instructions.md` | `.github/skills/` |
| Claude Code | A rule that imports the Copilot file | `.claude/rules/powershell-standards/`, whose rules import the Copilot files | `.claude/skills/` |
| Codex | `AGENTS.md` | Read on demand from `.github/instructions/` | `.agents/skills/` |

Things to know:

- The core file tells an agent that does not load the topic rules automatically to read them. Thus
  the installer installs the topic rules under `.github/instructions/` for each agent.
- The installer replaces a file that your project wrote only with `-Force`. When the project has
  its own `AGENTS.md` or `.github/copilot-instructions.md`, the installer does not change that
  file. A warning says how to connect the file to the standards.
- The installer never replaces three files, also not with `-Force`: `.github/powershell-attribution.md`,
  the configuration of a credential scanner, and `.github/workflows/credential-scan.yml`.
- The installer writes `PSScriptAnalyzerSettings.psd1` and the sync workflow with a first line that
  starts with `# Generated from`. While a copy has that first line, a later installation replaces
  it. To keep a change of your own, remove the line. The installer keeps the three values under
  `env` and the schedule of a sync workflow that it replaces.
- The installer installs the core rules in one file only, so that no agent loads them twice. It
  writes them to `.github/copilot-instructions.md`. GitHub Copilot reads that file, and a Claude
  Code rule imports it. Copilot also reads `AGENTS.md`, so that file is then a short pointer. Codex
  follows the pointer to the core rules. When you install for Codex only, or the project has its own
  `.github/copilot-instructions.md`, `AGENTS.md` contains the core rules.
- When you change `-Agent`, the installer removes the files that an earlier installation wrote for
  an agent that you no longer list.
- The installed files that an update replaces are generated. Do not edit them in your project,
  because the next update replaces them. The files that belong to the project are the exception.
  They are the three files that the installer never replaces, and a copy whose first line you
  removed. For the attribution file, see [Author attribution](#author-attribution).

### Author attribution

The installer also creates `.github/powershell-attribution.md`. This file is a short list of author
details: name, company, copyright holder, blog, LinkedIn, and Bluesky. Agents write the lines that
have a value into the `.NOTES` of new help. They also write them into the `Author`, `CompanyName`,
and `Copyright` keys of a new module manifest (DOC-18). Agents omit a line that has no value.

The file is yours. The installer creates it only when it is missing. The installer never changes it
afterwards, also not with `-Force`. Thus edit the file, and write your own details into it. Its
first content comes from [`standards/attribution/`](standards/attribution/README.md). That content
is the profile of the GitHub owner of the project when there is one, and an empty template
otherwise.

### Start a new module from the template

[Templates/Powershell-Module](Templates/Powershell-Module/README.md) is a small module. Its code
works, and its tests pass without a change. Copy the module. Install the standards into the copy.
Then run its tests:

```powershell
$projectPath = 'C:\Projects\MyModule'
Copy-Item -LiteralPath ./ai-powershell-standards/Templates/Powershell-Module -Destination $projectPath -Recurse
$install = @{
    ProjectPath = $projectPath
    IncludeAnalyzerSettings = $true
    IncludeSyncWorkflow = $true
}
./ai-powershell-standards/Tools/Install-CopilotStandards.ps1 @install
Invoke-Pester -Path (Join-Path -Path $projectPath -ChildPath 'Tests')
```

The README of the template then lists the six steps that make the copy your module. For example, you
rename the manifest and the root module, generate a GUID, and replace the functions of the template.
Two other folders under `Templates/` describe layouts and contain no code to copy. They are for
[a collection of scripts](Templates/Script-Collection/README.md) and for
[an application that has several modules](Templates/Enterprise-Application/README.md).

### Use this repository as a template

This repository is a GitHub template. The button **Use this template** on its GitHub page creates a
repository of your own with the same files. The agent files are already there. Thus GitHub Copilot,
Claude Code, and Codex follow the rules in it from the first commit.

A repository from the template is correct for two cases:

- **You want to try the standards.** Create the repository. Open it. Then ask an agent for a
  PowerShell function.
- **You want your own edition of the rules.** Change the files under `standards/`. Build the
  generated files again, as [Work on this repository](#work-on-this-repository) describes. Then set
  `STANDARDS_REPO` in the sync workflow of each project to your repository.

A repository from this template also contains the tools, the sources, and the examples of the
standards. Thus, for a new module or a set of scripts, the module template and the installer are a
better start.

## How each agent loads the rules

You do not need to configure anything for the three agents.

- **GitHub Copilot.** VS Code applies `.github/copilot-instructions.md` to each request. It applies
  each file under `.github/instructions/` to the files that match the `applyTo` pattern of that
  file. You need a setting only when the instruction files are in a different folder:

  ```json
  {
    "chat.instructionsFilesLocations": { ".github/instructions": true }
  }
  ```

- **Claude Code.** Claude Code finds `.claude/rules/` and its subfolders by itself. Two rules have
  no `paths`, and they load when a session starts. One imports the core rules, and the other imports
  the rules for pull requests. Each other rule loads its topic when Claude reads or edits a matching
  file. The rules import the Copilot files, so there is one copy to maintain.

  To see what is loaded, run `/memory` in Claude Code. The installer never changes your own
  `CLAUDE.md`.
- **Codex.** Codex reads `AGENTS.md`, which contains the core rules or refers to them. Codex then
  opens the topic file that the core rules name for the work.

## Use the skills

A skill is a procedure for one type of task. An agent loads a skill when a request matches the
description of the skill. Thus an ordinary request is sufficient: "Write a function that returns the
free disk space of a computer, with tests." With most agents, you can also name the skill directly,
for example `/powershell-new-function`.

| Skill | Ask for it when you want |
| --- | --- |
| `powershell-new-function` | A new function with its comment-based help and Pester tests |
| `powershell-new-module` | A new module: manifest, root module, `Public` and `Private` folders, a first function, and tests |
| `powershell-write-tests` | Tests for code that exists, or more coverage |
| `powershell-review` | A review against the rules, with each finding named by rule ID |
| `powershell-security-review` | A review for exposed secrets, unsafe credential handling, injection, and disabled certificate checks |
| `powershell-performance-review` | Performance problems found by measuring, and their fixes |
| `powershell-ci-pipeline` | A CI workflow that runs PSScriptAnalyzer and Pester with a coverage gate |
| `powershell-module-help` | Module help written as Markdown and built with Microsoft.PowerShell.PlatyPS |
| `powershell-logging` | Log files for a module or script with PSFramework, or one standard form for the logging it already has |
| `powershell-credential-scan` | A credential scan in CI with betterleaks, gitleaks, or trufflehog, and its first findings read one by one |
| `powershell-writing` | The text of a project in short, plain sentences: help, a README, a changelog, an error message, or a pull request |

## Keep a project up to date

```powershell
./Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule' -IncludeSyncWorkflow
```

When you installed the standards for fewer than all three agents, add `-Agent` with the same agents.
Without it, the command also installs the files of the others. The new workflow installs for the
agents of this command. `STANDARDS_AGENTS` in the workflow file names them.

The workflow runs weekly. It installs the files from this repository again, and opens a pull request
when a file changed. Read these two items before the first run:

- In your repository, enable **Settings > Actions > General > Workflow permissions > Allow GitHub
  Actions to create and approve pull requests**. Without this setting, the workflow cannot open the
  pull request.
- `STANDARDS_REF` in the workflow file names the branch, the tag, or the commit to install from. Its
  first value is `main`. To decide when updates arrive, set it to a release tag, such as `v2.1.0`,
  or to a commit. [CHANGELOG.md](CHANGELOG.md) lists what each release changed.

[Templates/Workflows](Templates/Workflows/README.md) describes the other settings of the workflow
and the files that it replaces.

## Scan for credentials

A credential that was committed stays in a repository after the commit that removes it. The
standards include a scan for such a credential. A project enables the scan when it names a scanner.
No scanner is the default:

```powershell
./Tools/Install-CopilotStandards.ps1 -ProjectPath 'C:\Projects\MyModule' -IncludeCredentialScan gitleaks
```

Here too, add `-Agent` when the project uses fewer than all three agents.

| File | What it is | Who owns it |
| --- | --- | --- |
| `.github/scripts/Invoke-CredentialScan.ps1` | The scan. It downloads the scanner at a fixed version, checks the SHA-256 of the download, finds a planted value first, and then scans the history of every branch and tag and the files. It never writes a value that it finds, and each run that completes says how much the ignore file and the configuration omit. | The standards. A later installation or sync replaces it. |
| `.github/workflows/credential-scan.yml` | Runs the scan on every pull request and every push to `main`. It names the version of the scanner and the hash of its archive, so the project decides when the scanner changes. | The project. The installer never replaces it, also not with `-Force`. |
| `.betterleaks.toml`, `.gitleaks.toml`, or `.trufflehog-exclude.txt` | The configuration of the chosen scanner. With the configuration for betterleaks, the scan does not report PowerShell expressions such as `$password = [System.Security.SecureString]::new()`. | The project. The installer never replaces it, also not with `-Force`. |

The first run in an existing repository usually reports placeholders in tests and samples. The
`powershell-credential-scan` skill installs the scan and reads those findings one by one. The user
revokes a real credential first. The skill omits nothing from the scan only to make the scan pass. A
project that already has a working scan keeps it, because the installer adds nothing without the
parameter.

The script works with betterleaks 2.x, gitleaks 8.x, and trufflehog 3.x. Its tests run all three
scanners on Linux, macOS, and Windows in CI.

## GitHub Actions

Two workflows are important for a project that uses the standards.

**The sync workflow** keeps the installed files current. See
[Keep a project up to date](#keep-a-project-up-to-date).

**A quality gate for your own code.** The
[CI rules](.github/instructions/powershell-cicd.instructions.md) give a workflow for pull requests.
The [Pester rules](.github/instructions/powershell-pester.instructions.md) give the gate script that
the workflow runs. Ask an agent to "set up CI for this module", and the `powershell-ci-pipeline`
skill adds both. You can also copy them from those files. The gate that they describe does these
things:

- It installs PSScriptAnalyzer and Pester at fixed versions, and runs with the least permissions.
- It fails when PSScriptAnalyzer reports a problem.
- It fails when the Pester result is not `Passed`. That check also finds a failed setup block and a
  file that failed discovery.
- It fails when no tests ran.
- It fails when coverage is below 80 percent.
- It runs the tests in a shuffled order and prints the seed. Thus the run finds a test that depends
  on a different test.
- It adds a job for Windows PowerShell 5.1 when the project declares support for 5.1.

The [CI integration guide](.github/instructions/pester-supporting-docs/cicd-integration.md) has the
longer form, which uploads the test results and the coverage as artifacts.

This repository runs the same type of gate on itself.
[quality-gates-pr.yml](.github/workflows/quality-gates-pr.yml) runs
[Invoke-QualityGate.ps1](Tools/Invoke-QualityGate.ps1) and markdownlint on each pull request. It also
runs the tests of the installer and of the examples on Windows PowerShell 5.1. See
[Work on this repository](#work-on-this-repository) for what the gate checks.

## Add your own rules

Put the rules of your project in your own files, not in the generated files:

- For GitHub Copilot, a file under `.github/instructions/` whose name does not start with
  `powershell-`.
- For Claude Code, your own `CLAUDE.md`, or a file under `.claude/rules/` outside the
  `powershell-standards` folder. The installer never changes `CLAUDE.md`.
- For Codex, your own `AGENTS.md`. The installer does not change a file that you wrote. Its warning
  names the line to add, so that the file refers to the standards.

The core rules state that an explicit instruction from the user takes precedence over them. When a
rule in this repository is wrong for many projects, change it here instead.


This is a rule file of a team for GitHub Copilot. Its path is
`.github/instructions/team.instructions.md`:

```markdown
---
applyTo: "**/*.ps1"
description: "Team rules for PowerShell"
---

# Team PowerShell rules

- Name internal modules with the `Contoso.` prefix.
- Read service endpoints from `Configuration/Endpoints.psd1`, never from a literal in the code.
- Functions that manage servers support bulk operations and report progress.
- Validate a server name with `[ValidatePattern('^(WEB|DB|APP|DC)\d{2}$')]` and an environment
  with `[ValidateSet('DEV', 'TEST', 'STAGE', 'PROD')]`.
- Use these error IDs: `E1001` server connectivity failure, `E1002` Active Directory operation
  failed, `E1003` SCOM integration error, `E1004` change management approval required.
```

For Claude Code, put the same rules in `.claude/rules/team.md`. That file has `paths:` and a list of
patterns in place of `applyTo`. Put a skill of your own in a folder whose name does not start with
`powershell-`. The folder has a `SKILL.md` file with a `name` and a `description`.

## Check code against the rules

```powershell
./Tools/Test-StandardsCompliance.ps1 -Path ./src
```

The script runs PSScriptAnalyzer with the settings file. It also has checks that PSScriptAnalyzer
does not have, such as a check for `throw` in an advanced function. Each finding names the rule that
the code breaks. A clean result does not prove that code follows each rule. Many rules need a
reader.

The script does not check the files of a different git checkout inside the folder: a worktree, a
clone, or a submodule. A warning names each such checkout. To check one, pass its folder to `-Path`.
In a folder that is not itself in a checkout, such as a folder of clones, the script checks all
files.

A project that departs from a rule on purpose records the departure in a comment directly above the
statement: `# Exception to ERR-11: <reason>` (DOC-22). The script then reports the finding with the
severity Information, and does not fail on it. A comment cannot excuse a security rule (SEC). That
finding keeps its severity, and the script reports the comment as well.

## Upgrading from a version before 2.0

Version 2.0 replaced the instruction files and the prompt files. Run the installer with
`-RemoveLegacyFiles`. Otherwise, the old files stay and contradict the new files.

| Before 2.0 | In 2.0 |
| --- | --- |
| `.github/prompts/new-function.prompt.md` | Skill `powershell-new-function` |
| `create-module`, `scaffold-project` | Skills `powershell-new-module` and `powershell-ci-pipeline` |
| `create-test` | Skill `powershell-write-tests` |
| `code-analysis`, `validate-standards` | Skill `powershell-review` |
| `security-review` | Skill `powershell-security-review` |
| `optimize-performance`, `performance-analysis` | Skill `powershell-performance-review` |
| `create-workflow` | Removed |
| Instruction files with mixed names | Twelve files named `powershell-<topic>.instructions.md` |
| `.claude/commands/powershell-standards/` | Removed with the prompt files. The installer installs the same skills for Claude Code. |
| Mirrored `powershell-standards/Examples/` | No longer installed. The rules have their own tested templates. |
| Installer parameters `-StandardsType` and `-LinkType` | Removed. The installer no longer creates project folders or links. |

Skills replaced the prompt files, because the documentation of VS Code says that prompt files run
only in a mode that VS Code will remove. Agents load a skill when a request matches its description.
With most agents, you can name a skill directly, for example `/powershell-review`.

[CHANGELOG.md](CHANGELOG.md) lists the rules whose meaning changed.

## Documentation

The rules, as the agents read them:

| Topic | File |
| --- | --- |
| Core rules and the function template | [copilot-instructions.md](.github/copilot-instructions.md) |
| Layout, naming, strings, paths, collections | [powershell-style](.github/instructions/powershell-style.instructions.md) |
| Functions, parameters, output | [powershell-functions](.github/instructions/powershell-functions.instructions.md) |
| Errors, strict mode, streams | [powershell-error-handling](.github/instructions/powershell-error-handling.instructions.md) |
| Secrets, credentials, untrusted input | [powershell-security](.github/instructions/powershell-security.instructions.md) |
| Comment-based help and comments | [powershell-help](.github/instructions/powershell-help.instructions.md) |
| Versions, lifecycle, differences on 5.1 | [powershell-version](.github/instructions/powershell-version.instructions.md) |
| Modules and releases to the PowerShell Gallery | [powershell-modules](.github/instructions/powershell-modules.instructions.md) |
| Pester 6 tests | [powershell-pester](.github/instructions/powershell-pester.instructions.md), with [thirteen guides](.github/instructions/pester-supporting-docs/) |
| Help built with PlatyPS | [powershell-platyps](.github/instructions/powershell-platyps.instructions.md) |
| CI workflows and build scripts | [powershell-cicd](.github/instructions/powershell-cicd.instructions.md) |
| README files | [powershell-readme](.github/instructions/powershell-readme.instructions.md) |
| Branches, commits, pull requests | [powershell-pull-requests](.github/instructions/powershell-pull-requests.instructions.md) |

Other documents:

- [Worked examples](powershell-standards/Examples/README.md): a function, a module with compiled
  help, and their tests.
- [Templates](Templates/Powershell-Module/README.md): the module to copy, and the
  [workflow template](Templates/Workflows/README.md).
- [CHANGELOG.md](CHANGELOG.md): what changed, and each statement that was corrected.
- [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md).

## Work on this repository

The rules are written in one place, under `standards/`. A script generates from these sources each
file that the agents read.

```text
standards/
    manifest.psd1      the list of rule files, their file patterns, and the skills
    core.md            the always-loaded core
    rules/             one file for each topic
    skills/            one folder for each skill
    examples/          the function template and the samples that rules and skills include, with tests
Tools/
    Build-AgentInstructions.ps1    generates the files below from standards/
    Install-CopilotStandards.ps1   installs the generated files into a project
    Test-StandardsCompliance.ps1   checks code against the rules
    Test-WritingProfile.ps1        checks the text of this repository against its writing profile
    Update-WritingProfileBaseline.ps1   lowers the permitted counts of that check
    Invoke-QualityGate.ps1         runs the tests and the coverage gate
    Get-NestedCheckout.ps1         lists the worktrees inside a folder, which the checks above leave out
    Invoke-CredentialScan.ps1      the credential scan that a project can have installed
    Find-DependencyUpdate.ps1      lists the pins in Dependencies.psd1 that have a newer release
.github/copilot-instructions.md, AGENTS.md                   generated
.github/instructions/powershell-*.instructions.md            generated
.claude/rules/powershell-standards/, and the three skills folders   generated
.github/instructions/pester-supporting-docs/                 written by hand
.github/instructions/powershell-evidence/                    written by hand
```

To change a rule:

1. Edit the file under `standards/`. Do not edit a generated file.
2. Run `./Tools/Build-AgentInstructions.ps1`.
3. Run `./Tools/Invoke-QualityGate.ps1`.

The gate runs each test, and fails when coverage is below 80 percent. The tests also check these
things:

- The generated files match their sources.
- Each PowerShell sample parses, passes the layout rules of `PSScriptAnalyzerSettings.psd1`, and is
  ASCII. The tests read the samples in the instructions, in this README, and in the other documents
  that [CONTRIBUTING.md](CONTRIBUTING.md) names.
- Each file that the instructions mention exists.
- The PowerShell of the repository itself passes `Test-StandardsCompliance.ps1`.

When a rule states how PowerShell or Pester behaves, test the statement before you write it. Test it
on PowerShell 7.6 and Windows PowerShell 5.1. When the statement is about PowerShell 7.7, test it on
PowerShell 7.7 as well. The gate also compares the text with a writing profile. "The writing profile
check" in CONTRIBUTING.md says how.

The worked examples under [powershell-standards/Examples](powershell-standards/Examples/README.md) follow the rules
and have tests.

## Contributing

[CONTRIBUTING.md](CONTRIBUTING.md) has this information:

- The layout of the repository.
- The conventions that are easy to break.
- The checks to run.
- The form of a pull request.

Each change here goes to each consuming repository on its next sync. Thus open an issue first for a
change that is more than a fix.

## Measuring adoption

No benchmark study supports this repository. Thus the repository makes no claims about the effect of
the standards on your team. Measure the effect in your own environment. The checks give most of the
data that you need:

- PSScriptAnalyzer findings for each pull request, by severity
- Findings from `Test-StandardsCompliance.ps1`, by rule ID
- Test coverage and the pass rate from the Pester gate
- Help completeness: comment-based help on every function, and the markdownlint result.

For a real comparison, record these numbers before and after you adopt the standards.

## Support

- **Questions, bugs, and rules that are wrong or out of date**: open a GitHub issue.
  [CONTRIBUTING.md](CONTRIBUTING.md) says what to include.
- **Security vulnerabilities**: report privately, as [SECURITY.md](SECURITY.md) describes.

## Acknowledgments

- **PowerShell Community**: For the excellent best practices and the style guidelines that it
  established.
- **GitHub Copilot Team**: For the instruction system, which a project can extend.
- **Enterprise PowerShell Users**: For validation and feedback from real use.

A large part of the format of the rules comes from the
[PSStyleGuide](https://github.com/franklesniak/PSStyleGuide) of Frank Lesniak:

- Requirement keywords.
- Rules that are short enough to check.
- Reasons that are apart from the rules.
- Agent files that a script generates from one source.

Six rules also come from that guide, after tests: STY-07, STY-23, STY-34, STY-35, ERR-32, and
VER-10.

## License

MIT. See [LICENSE](LICENSE).
