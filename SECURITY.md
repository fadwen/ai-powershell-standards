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
passes, and changes nothing. It returns its findings as objects.

`Tools/Build-AgentInstructions.ps1` writes the generated agent files in this repository from the
sources under `standards/`. With `-Check`, it writes nothing.

`Tools/Invoke-QualityGate.ps1` runs the tests and writes `coverage.xml` in the repository root.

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
  earlier installation wrote them. `-Force` replaces a file that the project wrote itself.
- It never changes the `CLAUDE.md` of the project.
- `-RemoveLegacyFiles` removes the files that earlier versions installed or mirrored. The mirrored
  `powershell-standards/` folder is one of them.
- `-IncludeSyncWorkflow` installs the sync workflow, and never replaces one that the project wrote.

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
