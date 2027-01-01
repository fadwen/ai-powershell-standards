# Security

## Reporting a vulnerability

Please report a vulnerability privately with
[the private vulnerability reporting of GitHub](https://github.com/fadwen/ai-powershell-standards/security/advisories/new),
not in a public issue. You will get an acknowledgment in a few days, and a fix or a mitigation when
one is ready. The pull request of the fix credits the report, unless you ask for something
different.

## Why this repository matters for security

Most of the content of this repository is text. But other repositories trust this text in two ways:

- **AI coding agents follow it.** GitHub Copilot, Claude Code, and Codex load the instruction files,
  the rules, and the skills as guidance. They write code that agrees with this guidance. An
  instruction is a vulnerability when it tells an agent to do one of these things:
  - Weaken a control.
  - Leak a secret.
  - Run a remote script.
  - Ignore the user.

  This is true for an instruction that arrived by mistake and for one that arrived on purpose. A
  sample that the text shows as the secure pattern, but that is not secure, is also a vulnerability.
- **The sync workflow copies it into other repositories.** A consuming repository runs
  `sync-copilot-standards.yml`. That workflow checks out this repository at the reference that it
  names, and installs the files from it. A change that is merged here goes to each consuming
  repository that installs from `main`, on its next sync. It arrives as a pull request that the
  consuming repository must still merge.

Report each of the two types of problem in the same way as a vulnerability in code.

## What the tooling touches

`Tools/Test-StandardsCompliance.ps1` reads the PowerShell files under the path that the caller
passes, and changes nothing. It returns its findings as objects. `Tools/Test-WritingProfile.ps1` and
`Tools/Get-NestedCheckout.ps1` also read files and write none.

`Tools/Build-AgentInstructions.ps1` writes the generated agent files in this repository from the
sources under `standards/`. With `-Check`, it writes nothing.

`Tools/Update-WritingProfileBaseline.ps1` writes `Tools/WritingProfileBaseline.psd1`.

`Tools/Invoke-QualityGate.ps1` runs the tests and writes `coverage.xml` in the repository root.
Some tests of the credential scan download and run betterleaks, gitleaks, and trufflehog. They run
in CI. On your own computer, they run only when the environment variable
`CREDENTIAL_SCAN_INTEGRATION` is `1`.

`Tools/Invoke-CredentialScan.ps1` downloads a program and runs it:

- It downloads the release archive of betterleaks, gitleaks, or trufflehog from the releases of
  that scanner on GitHub, at one fixed version.
- Before it unpacks the archive, it compares the SHA-256 of the archive with the value that it has
  for that version.
- It unpacks the archive into a new folder under the temporary folder, and runs the scanner over the
  repository.
- It reports a finding with its place and never with its value. It sends nothing that it finds to
  the service that the value seems to belong to.

`Tools/Find-DependencyUpdate.ps1` sends requests to the PowerShell Gallery and to `api.github.com`,
to find newer releases of the pins. It changes nothing. When the environment variable `GH_TOKEN` is
set, the requests to GitHub send it. No request to GitHub follows a redirect, so the token goes only
to `api.github.com`.

`Tools/Install-CopilotStandards.ps1` writes into the project folder that the caller passes, and
supports `-WhatIf`:

- It replaces the files that the standards own:
  - `.github/instructions/powershell-*.instructions.md`.
  - The Pester guides in `.github/instructions/pester-supporting-docs/` and the evidence files in
    `.github/instructions/powershell-evidence/`.
  - `.claude/rules/powershell-standards/`.
  - The skills whose names start with `powershell-`.

  It removes the files in those locations that it no longer installs.
- It writes `.github/copilot-instructions.md` and `AGENTS.md` only when the project has none or an
  earlier installation wrote them.
- It never changes the `CLAUDE.md` of the project.
- It creates `.github/powershell-attribution.md` when the project has none, and never changes it
  afterwards.
- `-IncludeAnalyzerSettings` installs `PSScriptAnalyzerSettings.psd1`.
- `-IncludeCredentialScan` installs three files:
  - `.github/scripts/Invoke-CredentialScan.ps1`.
  - A workflow that runs that script for each pull request and each push to `main`.
  - A configuration for the scanner.

  The scan script belongs to the standards. While the project has it, each later installation
  replaces it, with or without the parameter. The workflow and the configuration belong to the
  project, and the installer never replaces them. That workflow downloads and runs the scanner in
  the CI of the consuming repository.
- `-RemoveLegacyFiles` removes the files that earlier versions installed or mirrored. The mirrored
  `powershell-standards/` folder is one of them.
- `-IncludeSyncWorkflow` installs the sync workflow.
- Four of these files can be the project's own: `.github/copilot-instructions.md`, `AGENTS.md`,
  `PSScriptAnalyzerSettings.psd1`, and the sync workflow. `-Force` replaces each of them. Without
  `-Force`, the installer replaces one of them only when an earlier installation wrote it. The
  installer writes each with a line that starts with `Generated from`, and a copy without that line
  is the project's own. It replaces the sync workflow only when `-IncludeSyncWorkflow` is given.
- `-Force` never replaces the attribution file, the workflow of the credential scan, or the
  configuration of the scanner.

The installed sync workflow runs with `contents: write` and `pull-requests: write` in the consuming
repository. It runs the installer and proposes the result as a pull request. It never pushes to the
default branch. Its actions are pinned to commit IDs.

Of the worked examples under `powershell-standards/Examples/`, only `Basic-Function-Example.ps1`
connects to a different computer. It queries the computers that the caller names through CIM, and
changes nothing. The service of the module example is simulated and connects to nothing. The tests
of the examples mock each call that would leave the computer.

`Documentation/Anti-Patterns/Test-QualityGates.ps1` breaks the coding standards on purpose, so that
the quality gates have something to find. It contains no real credentials and no queries that permit
injection. The installer never installs it into a consuming repository.

## Supported versions

This repository has releases, but only the default branch receives fixes. A release tag does not
receive a fix. A consuming repository that installs from `main` receives each fix through its next
sync. A consuming repository that set `STANDARDS_REF` to a release tag or a commit does not. It
receives a fix only when it changes that value to a version that contains the fix.
