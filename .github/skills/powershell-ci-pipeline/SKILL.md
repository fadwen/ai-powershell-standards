---
name: powershell-ci-pipeline
description: Add or fix a CI workflow for a PowerShell project that runs PSScriptAnalyzer and Pester with a coverage gate. Use when asked to set up, create, or repair CI, GitHub Actions, or quality gates for PowerShell code.
---

# Set up CI for a PowerShell project

Unless it is already loaded, read `.github/instructions/powershell-cicd.instructions.md` first. It has
the rules, a workflow for pull requests, and a workflow for publishing.

## Steps

1. Look at what exists: the workflow files, a build script, the test folder, and the module manifest.
   When an existing workflow already runs the checks of the project, extend it. Do not add a second one
   that does the same job. In a workflow that you extend, make the PSScriptAnalyzer step do what step 3
   says.
2. Find what the project supports in its manifest and its `#requires` lines:
   - PowerShell 7.6 only, or Windows PowerShell 5.1 as well.
   - The operating systems.

   Make the list of jobs from that. Do not add a version or an operating system that the project does
   not declare. When the project declares no operating system, use `ubuntu-latest`, as the workflow of
   the CI rules does. When the code is Windows-only, use `windows-latest`.
3. Add the pull request workflow from the CI rules. Besides pull requests, the CI pipeline runs on
   pushes to the main branch and on a nightly schedule (CIC-17). The pull request workflow of the
   rules has only the first trigger, so add the other two. The workflow with several jobs shows
   them. The workflow does these things:
   - It installs PSScriptAnalyzer and Pester at fixed versions.
   - It runs PSScriptAnalyzer, and fails when there is a finding. For a folder, the call passes
     `-Recurse`. Without it, PSScriptAnalyzer reads only the files directly in that folder. `-Path`
     names the folder itself, not a pattern such as `*.ps1`. A severity list names `ParseError`
     (CIC-01).
   - It runs the test gate.
4. Put the test gate in a script in the repository, so that developers can run the same check locally.
   Unless the project keeps its build scripts in another folder, name the script
   `Tests/Invoke-Tests.ps1`. Use the runner in
   `.github/instructions/pester-supporting-docs/test-execution.md`. In the job that has the coverage
   gate, pass `-CodeCoverage`.

   The alternative is the minimal gate in `.github/instructions/powershell-pester.instructions.md`,
   which has no parameters. Set these paths to the real folders of the project:
   - In the minimal gate, the test path and the coverage paths.
   - In the runner, the coverage paths of `PesterConfiguration.psd1`, and `$testRoot` when the tests are
     not in `Tests`.
5. When you use the runner, add these things:
   - Beside the runner, in the same folder: `TestRunnerHelpers.ps1`, with each function that the
     runner calls. `Test-TestEnvironment`, `Get-TroubleshootingHint`, and `New-TestReport` are in the
     guide of step 4. `Merge-Hashtable`, `Get-PesterConfiguration`, and `Test-PesterConfiguration`
     are in `.github/instructions/pester-supporting-docs/pester-configuration.md`.
   - Beside the runner: `PesterConfiguration.psd1` from the second guide. A file for one
     environment, such as `PesterConfiguration.CI.psd1`, is optional.
   - In the test folder: a `TestData` folder. The runner throws when the folder is missing. Git does
     not keep an empty folder, so put a file in it.

   The runner writes its summary and the commands for the CI system with `Write-Host`. It has a
   suppression for that finding of PSScriptAnalyzer. Keep the suppression and its justification
   (DOC-23).
6. When the repository has no `PSScriptAnalyzerSettings.psd1`, offer to add the one in the CI rules.
   First say that the file can cause many layout findings in the existing code.
7. When the repository has no `.gitattributes` file, add one that contains `* text=auto eol=lf`
   (CIC-11). The tests then see the same line endings on each runner.
8. When the module ships compiled help, add the help checks from
   `.github/instructions/powershell-platyps.instructions.md`.
9. Check the syntax of the workflow file. When you can, run the gate script locally.

## Report

Say these things:

- Which files you added or changed.
- What each job runs.
- What you ran locally.

A workflow is not verified until it ran on the CI system. Say so. Do not claim that it passes.

Unless the user asked for them, do not add steps that publish, sign, or deploy.

When the project has no credential scan (CIC-23), say so and name the `powershell-credential-scan`
skill. Unless the user asks for it, do not add a scan. A scan uses the CI time of the project, and the
user chooses the scanner.
