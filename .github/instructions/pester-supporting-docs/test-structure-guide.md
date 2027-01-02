# Pester Test Structure Guide

This guide covers where to put test files, how each file loads what it needs, shared setup files,
and tags. It supports rules TST-01 to TST-04 in
[powershell-pester.instructions.md](../powershell-pester.instructions.md). The behavior described
here was measured on Pester 6.3.0.

Do not use emoji in generated code, documentation, or test output. Use plain text and standard
ASCII characters only (STY-06, TST-07).

## Test Directory Layout

Organize the tests of a project in this layout:

```text
<repository root>
|-- ModuleName.psd1
|-- ModuleName.psm1
|-- Public/
|-- Private/
|-- Classes/
|-- Tests/
|   |-- Unit/
|   |   |-- Public/
|   |   |   |-- Get-ServerHealth.Tests.ps1
|   |   |   `-- Set-Configuration.Tests.ps1
|   |   |-- Private/
|   |   |   |-- Test-Connection.Tests.ps1
|   |   |   `-- Format-Output.Tests.ps1
|   |   `-- Classes/
|   |       `-- ServerManager.Tests.ps1
|   |-- Integration/
|   |   |-- EndToEnd/
|   |   |   `-- CompleteWorkflow.Tests.ps1
|   |   `-- SystemIntegration/
|   |       `-- ExternalServices.Tests.ps1
|   |-- Performance/
|   |   |-- Benchmarks/
|   |   |   `-- ExecutionTime.Tests.ps1
|   |   `-- LoadTests/
|   |       `-- MemoryUsage.Tests.ps1
|   |-- Security/
|   |   |-- InputValidation/
|   |   |   `-- ParameterSanitization.Tests.ps1
|   |   `-- CredentialHandling/
|   |       `-- SecureCredentials.Tests.ps1
|   |-- TestData/
|   |   |-- server-cases.psd1
|   |   |-- sample-data.json
|   |   |-- test-config.psd1
|   |   `-- mock-responses.json
|   |-- TestHelpers/
|   |   |-- TestHelpers.ps1
|   |   |-- MockFactory.ps1
|   |   `-- TestDataGenerator.ps1
|   |-- Results/
|   |   |-- Coverage.xml
|   |   `-- TestResults.xml
|   |-- Pester.BeforeContainer.ps1    optional: setup for Tests/ and below
|   |-- PesterConfiguration.psd1      standard configuration
|   |-- PesterConfiguration.Development.psd1  settings that differ for one environment
|   |-- PesterConfiguration.CI.psd1
|   |-- TestRunnerHelpers.ps1         functions that the runner dot-sources
|   `-- Invoke-Tests.ps1              test runner, applies the CI gate
`-- Pester.BeforeContainer.ps1        optional: setup for every test file
```

- The first level under `Tests` is the test type, and the second level is the category within it.
  The `Performance` and `Security` folders contain the tests that TST-43 requires. These are
  performance tests for a function that processes more than 100 items, and security tests for
  credential handling and input validation.
- Reports that a run writes go to `Tests/Results`. Do not commit that folder.
- These files are in `Tests`:

  - `PesterConfiguration.psd1` and the settings files of the environments. See
    [Pester Configuration Guide](./pester-configuration.md#settings-for-each-environment).
  - The runner script `Invoke-Tests.ps1` with its helper file. See
    [Test Execution Guide](./test-execution.md#the-test-runner-script).
- The subfolders of `TestData` are in
  [Test Data Management Guide](./test-data-guide.md#data-files).

Pester does not require a layout. It runs every `*.Tests.ps1` file under the paths that it is given.
Each of these two alternatives can replace the matching part of the layout above:

- A small module has `Tests/Unit` and `Tests/Integration` without the second level, or has every
  test file directly in `Tests` (MOD-01).
- The runner script, its helper file, and the settings files are in a `build` folder beside `Tests`.
  Both folders are one level below the repository root. A script that builds its paths from
  `$PSScriptRoot` thus works in either folder.

```text
|-- build/
|   |-- Invoke-Tests.ps1                      test runner, applies the CI gate
|   |-- TestRunnerHelpers.ps1                 functions that the runner dot-sources
|   |-- PesterConfiguration.psd1              standard configuration
|   |-- PesterConfiguration.Development.psd1  settings that differ for one environment
|   `-- PesterConfiguration.CI.psd1
|-- Tests/
|   `-- Results/                              reports of a run, not committed
```

### What Goes in One File

- Public functions: write one test file for each public function.
- Private functions: group related private functions in a single test file. Test them inside
  `InModuleScope` (TST-21).
- Classes: write one test file for each class.
- Integration tests: group them by business workflow or by the system that is integrated.

TST-01 says the same by source file: one test file for each source file. Where each function has its
own source file, the two forms give the same files.

### Contract Tests

A contract test asserts something about the module as a whole, in a file of its own. FUN-05 asks for
a contract test that refuses a `$script:` read inside a job or a parallel block. The reason is that
such a block does not see the state of the module. The test parses each source file. It thus needs
no mock and does not load the module:

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    # The file is in Tests/Unit, so the repository root is two levels up.
    $repositoryRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $fileCases = foreach ($folder in 'Public', 'Private') {
        $sourceFolder = Join-Path -Path $repositoryRoot -ChildPath $folder
        foreach ($file in Get-ChildItem -LiteralPath $sourceFolder -Filter '*.ps1' -File) {
            @{ FileName = $file.Name; FullPath = $file.FullName }
        }
    }
}

Describe 'Background scope contract' -Tag 'Unit', 'Contract' {
    It 'Reads no $script: variable inside a job or parallel block in <FileName>' -ForEach $fileCases {
        $ast = [System.Management.Automation.Language.Parser]::ParseFile($FullPath, [ref]$null, [ref]$null)
        $workerCalls = $ast.FindAll({
                param($node)
                $node -is [System.Management.Automation.Language.CommandAst] -and (
                    $node.GetCommandName() -in 'Start-Job', 'Start-ThreadJob' -or
                    $node.Extent.Text -match '\s-Parallel\b')
            }, $true)
        $scriptReads = foreach ($call in $workerCalls) {
            $call.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.VariableExpressionAst] -and
                    $node.VariablePath.UserPath -like 'script:*'
                }, $true)
        }

        @($scriptReads | ForEach-Object { $_.Extent.Text }) -join ', ' | Should-BeString ''
    }
}
```

These results were measured on Pester 6.3.0 under PowerShell 7.6 and Windows PowerShell 5.1:

- The test fails for a file that reads `$script:prefix` inside `ForEach-Object -Parallel` or
  `Start-Job`.
- The test passes for a file whose block uses `$using:` or `-ArgumentList`.

## File Naming

- Unit tests: `FunctionName.Tests.ps1`
- Integration tests: `ComponentName.Tests.ps1`
- Performance tests: `PerformanceArea.Tests.ps1`
- Security tests: `SecurityArea.Tests.ps1`

TST-01 names a test file after the file that it tests, `<FileName>.Tests.ps1`. Thus
`Get-ServerHealth.Tests.ps1` tests `Get-ServerHealth.ps1`, and `ModuleName.Tests.ps1` tests the
module as a whole. For a function in its own source file, both forms give the same name.

When no single source file matches, you can take the name from the function, the component, or the
area. That is the usual case for integration, performance, and security tests.

The suffix is the `Run.TestExtension` option. You can change the option, but keep it at its default.

### Test Names

Name each test after the behavior that it shows. The templates start every name with `Should`, as in
`'Should retry on transient failures'`. The samples of this guide use the alternative, a name that
states the behavior directly, such as `'Retries on a transient failure'`. Keep one form within a
file. Unless the name needs expansion, write it in single quotes (STY-21).

## Self-Contained Test Files

Pester 6 discovers one file and runs it before it discovers the next. Pester 5 discovered every file
first. In a parallel run, Pester discovers and runs each file in its own runspace.

Each file thus sets up everything that it needs, in two places (TST-02):

- `BeforeDiscovery` builds the data that decides which tests there are: the data for `-ForEach`.
- The top-level `BeforeAll` loads what the tests need when they run: the code under test and helpers.

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    # The file is in Tests/Unit/Public, so the Tests folder is two levels up.
    $testsRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $dataPath = Join-Path -Path $testsRoot -ChildPath 'TestData'
    $data = Import-PowerShellDataFile -LiteralPath (Join-Path -Path $dataPath -ChildPath 'server-cases.psd1')
    $serverCases = $data.Cases
}

BeforeAll {
    $testsRoot = Split-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -Parent
    $repositoryRoot = Split-Path -Path $testsRoot -Parent
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $repositoryRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ModuleName.psd1')
    }

    $helperPath = Join-Path -Path $testsRoot -ChildPath 'TestHelpers'
    . (Join-Path -Path $helperPath -ChildPath 'TestHelpers.ps1')
}

Describe 'Get-ServerHealth' -Tag 'Unit', 'Public' {
    It 'Reports <Expected> for <ComputerName>' -ForEach $serverCases {
        Mock -CommandName Test-Connection -ModuleName ModuleName -MockWith { $Reachable }

        $result = Get-ServerHealth -ComputerName $ComputerName

        $result.Status | Should-Be $Expected
    }
}
```

A variable that is assigned in `BeforeDiscovery` does not exist when the tests run. The sample thus
assigns `$testsRoot` in both blocks. The cases reach the tests only through `-ForEach`. In the flat
layout, the file is one level higher, and one `Split-Path` is enough.

You can write the same path in one string with forward slashes:
`"$PSScriptRoot/../../../ModuleName.psd1"`. In a measurement on Windows under PowerShell 7.6 and
Windows PowerShell 5.1, that form imported the module and dot-sourced a helper. Do not write it with
backslashes, which separate folders on Windows only. In code that runs on 5.1, do not pass more than
one child path to `Join-Path`. The samples in these guides use `Split-Path` and `Join-Path`.

In a sequential run, a module that an earlier file imported is still loaded. A file with a missing
import can thus pass by accident. It fails when it runs alone or in a parallel run. To check that a
file is self-contained, run it alone:

```powershell
Invoke-Pester -Path ./Tests/Unit/Public/Get-ServerHealth.Tests.ps1
```

## Shared Setup Files

When many files need the same setup, put it in one place. Do not repeat it in every file. From
Pester 6.1, that place is a file named `Pester.BeforeContainer.ps1`.

The source of Pester marks the mechanism as experimental. Thus add the first such file to a project
only when the user asks for it (TST-48). When many files repeat the same setup, propose such a file.
When the user agrees, or the project already has such a file, use the file.

The file supplements the setup of each test file and does not replace it. Each test file still loads
what it needs in its own `BeforeAll`. You can thus still discover and run each file alone (TST-02).

Before Pester discovers and runs a test file, Pester dot-sources the `Pester.BeforeContainer.ps1`
files for that test file, the outermost first. These are all such files between the repository root
(`Run.RepoRoot`) and the folder of the test file. Pester does this in sequential runs, in parallel
runs, and in a discovery-only run (`Run.SkipRun`).

### Discovery Time and Run Time

A setup file follows the same rule as a test file. Its top-level code runs during discovery only. In
the setup file, put what the tests need at run time in a `BeforeAll`.

```powershell
# Pester.BeforeContainer.ps1 at the repository root

# Discovery: keep only what a -ForEach or a BeforeDiscovery block needs.
$loadedCopies = @(Get-Module -Name ModuleName)
if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $PSScriptRoot) {
    # The copy in this folder is the code under test, and it has to be the only one loaded.
    $loadedCopies | Remove-Module -Force
    Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'ModuleName.psd1')
}
$supportedRegions = @(
    @{ Region = 'westeurope' }
    @{ Region = 'northeurope' }
)

# Run time: what the tests themselves use. This file runs before every test file, so a forced
# import here costs the same as one in every test file.
BeforeAll {
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $PSScriptRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $PSScriptRoot -ChildPath 'ModuleName.psd1')
    }

    $helperRoot = Join-Path -Path $PSScriptRoot -ChildPath 'Tests'
    $helperRoot = Join-Path -Path $helperRoot -ChildPath 'TestHelpers'
    . (Join-Path -Path $helperRoot -ChildPath 'TestHelpers.ps1')
}
```

This table shows what a statement in a setup file can reach. It was measured on Pester 6.3.0 in
sequential and parallel runs:

| Statement in the setup file | Visible during discovery | Visible to the tests |
| --- | --- | --- |
| Top-level variable assignment | Yes | No, it reads as `$null`. Under strict mode, the read is an error. |
| Top-level function definition or dot-sourced file | Yes | No, `CommandNotFoundException` |
| Top-level `Import-Module` | Yes | Yes, because a loaded module stays in the session |
| Variable or function defined inside `BeforeAll` | No | Yes |

When top-level setup does not reach the tests, no warning appears. A setup file written for Pester
6.1 has no `BeforeAll` and needs this change. See
[Pester 6 Migration Guide](./v6-migration.md#the-setup-file-needs-a-beforeall).

Two more requirements:

- Build every path from `$PSScriptRoot` (TST-03). The file runs before each test file in sequential
  and in parallel runs. A relative path would resolve against the working directory of that moment.
  The `Run.BeforeContainer` script block option of 6.0 had no file from which to build a path.
  Pester 6.1 removed the option for that reason.
- The files run once for each test file. Thus what they do must be safe to repeat.

A setup file imports the module and loads shared helpers for the files that depend on it. It does
not replace TST-02: each test file still loads the code under test in its own `BeforeAll`.

### Setup for One Folder

A setup file in a subfolder applies to that folder and below, after the files above it:

```powershell
# Tests/Unit/Pester.BeforeContainer.ps1
BeforeAll {
    $script:storageKind = 'memory'
}
```

```powershell
# Tests/Integration/Pester.BeforeContainer.ps1
BeforeAll {
    $script:storageKind = 'database'
}
```

Pester dot-sources each file for one test file at a time. A test under `Tests/Integration` thus
never sees the value that `Tests/Unit` set, whichever runs first.

When a folder must have none of the setup above it, start its setup file with the
`#pester:no-inherit` directive. That file still applies. The files above it do not:

```powershell
# Tests/Docs/Pester.BeforeContainer.ps1
#pester:no-inherit
BeforeAll {
    $script:storageKind = 'none'
}
```

The result object records which setup files applied to each test file, outermost first:

```powershell
$result = Invoke-Pester -Path ./Tests -PassThru
foreach ($container in $result.Containers) {
    $container.Item.Name
    foreach ($setupFile in $container.BeforeContainerFile) {
        "    $setupFile"
    }
}
```

### When a Setup File Does Not Run

The search starts at `Run.RepoRoot`, and Pester considers nothing above it. When the option is not
set, Pester finds the root from the current location. Some runs can thus miss the setup files
without any message. Examples are a run started outside the repository, and one in a checkout that
has neither a `.git` folder nor a `.git` file. Pester 6.2.0 does not find the root of a worktree or
a submodule, where `.git` is a file.

Set the option in scripts and CI jobs. See
[Pester Configuration Guide](./pester-configuration.md#runreporoot).

## Hidden Folders and Excluded Paths

Pester 6 finds test files in folders that have the hidden attribute, and in dot-prefixed folders
such as `.build`. Pester 5 skipped hidden folders. Pester never searches folders named `.git`,
`.svn`, and `.hg`.

To omit a folder from a run, set `Run.ExcludePath`. Pester compares each entry with the full path of
every test file. An entry is thus either a full folder or file path, or a wildcard pattern that
matches the full path. A relative entry such as `./.build` matches nothing. In this sample,
`$testRoot` contains the full path of the `Tests` folder:

```powershell
$fixturePath = Join-Path -Path $testRoot -ChildPath 'Fixtures'

$configuration.Run.ExcludePath = @(
    $fixturePath
    '*/.build/*'
)
```

## Tags

Tag every `Describe` block (TST-04). A tag on a block applies to every test inside it. Use
consistent tags: one for the test type, and one for the category within it. They match the two
folder levels of the layout:

```powershell
Describe 'Get-ServerHealth' -Tag 'Unit', 'Public' {
    # Unit tests for a public function
}

Describe 'Complete workflow' -Tag 'Integration', 'EndToEnd' {
    # Integration tests
}

Describe 'Execution time' -Tag 'Performance', 'Benchmark' {
    # Performance tests
}

Describe 'Parameter validation' -Tag 'Security', 'InputValidation' {
    # Security tests
}
```

Where it helps to select tests, you can add a further tag such as `Slow`.

A tag filter with several tags selects a test that has any one of them.
`Filter.Tag = 'Unit', 'Slow'` runs every test tagged `Unit` and every test tagged `Slow`. To make a
selection smaller, combine `Filter.Tag` with `Filter.ExcludeTag`.

### The Reserved Tag None

Pester 6 reserves `None` (in any letter case) as a filter value. The value selects tests that have
no tag on themselves or on any parent block. Do not use it as a tag name (TST-04). The filter `None`
selects a `Describe` block tagged `None` together with every untagged test.

```powershell
Invoke-Pester -Path ./Tests -TagFilter 'None'                 # only untagged tests
Invoke-Pester -Path ./Tests -ExcludeTagFilter 'None'          # only tagged tests
Invoke-Pester -Path ./Tests -TagFilter 'None', 'Integration'  # untagged tests and Integration tests
```

When every test of a suite has a tag, `-TagFilter 'None'` runs zero tests. When you read that run
interactively, look at the `Passed` and `Failed` counts in the summary. Do not look at the counts of
discovered tests, which stay at the full size of the suite.

This was measured on 6.3.0 with three tagged tests and one untagged test. The summary reads
`Tests Passed: 1, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 3`. Two other counts include the
tagged tests: the count after a file, `(2 tests)`, and the `Discovery found 4 tests` line of a
discovery-only run.

### Finding Untagged Tests

A discovery-only run with the `None` filter lists the tests that have no tag. Count the tests whose
`ShouldRun` property is set, because that is the property that the filter sets.

```powershell
# In a script in the Tests folder or in the build folder
$repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
$testRoot = Join-Path -Path $repositoryRoot -ChildPath 'Tests'

$configuration = New-PesterConfiguration
$configuration.Run.Path = $testRoot
$configuration.Run.RepoRoot = $repositoryRoot
$configuration.Run.SkipRun = $true
$configuration.Run.PassThru = $true
$configuration.Filter.Tag = 'None'
$configuration.Output.Verbosity = 'None'

$result = Invoke-Pester -Configuration $configuration

$untagged = @($result.Tests | Where-Object -Property ShouldRun)
if ($untagged.Count -gt 0) {
    $names = $untagged.ExpandedPath -join [Environment]::NewLine
    throw "$($untagged.Count) test(s) have no tag:$([Environment]::NewLine)$names"
}
```

Do not use `TotalCount` or `PassedCount` for this check:

| Property | Behavior with `Filter.Tag = 'None'` |
| --- | --- |
| `TotalCount` | Counts every discovered test and ignores the filter, so it is never zero for a suite that has tests. |
| `PassedCount` | Counts untagged tests that ran and passed. It misses an untagged test that fails, and it is 0 with `Run.SkipRun`. |
| `ShouldRun` | Set on exactly the tests that the filter selected, with or without `Run.SkipRun`. |

This was measured on Pester 6.3.0 with three tagged and two untagged tests, one of which fails.
`TotalCount` is 5, `PassedCount` is 1, and two tests have `ShouldRun` set.

## Directives in a Test File

A directive is a comment that Pester reads from the file before it runs the file. Pester matches a
directive only in a comment that starts with `#` and then the directive. It never matches one in a
string or in a block comment, so `<# #pester:no-parallel #>` is not a directive. Pester 6.3.0
compares the text of each comment with a pattern that starts with `^#\s*pester:`. The text of a
block comment starts with `<#`.

| Directive | Where | Effect |
| --- | --- | --- |
| `#pester:no-parallel` | Test file | The file runs in the calling session after the parallel batch. See [Test Execution Guide](./test-execution.md#which-files-to-opt-out). |
| `#pester:no-shuffle` | Test file | The file keeps its declared order when `Run.Shuffle` is on. See [Test Execution Guide](./test-execution.md#shuffled-test-order). |
| `#pester:no-inherit` | Setup file | Setup files in the folders above do not apply. See [Setup for One Folder](#setup-for-one-folder). |

## Checking the Structure

A discovery-only run checks every file and runs no test. The run fails for these files:

- A file with a `-ForEach` value that is empty or `$null`.
- A file that throws during discovery.
- A file that uses a removed parameter such as `-Focus`.

The script uses `$repositoryRoot` and `$testRoot` as set in the previous script.

```powershell
$configuration = New-PesterConfiguration
$configuration.Run.Path = $testRoot
$configuration.Run.RepoRoot = $repositoryRoot
$configuration.Run.SkipRun = $true
$configuration.Run.PassThru = $true

$result = Invoke-Pester -Configuration $configuration

if ($null -eq $result) {
    throw 'Pester found no test files.'
}

if ($result.Result -ne 'Passed') {
    $failedFiles = foreach ($container in $result.FailedContainers) {
        "$($container.Item)"
    }
    throw "Discovery failed in $($result.FailedContainersCount) file(s): $($failedFiles -join ', ')"
}
```

Run this check in CI before the real test job. It is fast and finds structural errors early.

## Documentation

- Include the performance baselines and the expected figures with the performance tests.
- Document what test data the tests require and how to prepare it.
- Keep the guidance on how to run the tests in the main test runner, `Invoke-Tests.ps1`.

## Checklist

- The file has these properties (TST-01):

  - Its name is that of the function, class, component, or source file that it tests, and ends in
    `.Tests.ps1`.
  - It starts with the `#Requires` line for Pester 6.3.0.
- The file loads the code under test in its own top-level `BeforeAll`. When discovery needs the
  code, the file also loads it in `BeforeDiscovery` (TST-02).
- The file builds the data for `-ForEach` in `BeforeDiscovery`, and the list cannot be empty or
  `$null` (TST-02, TST-30).
- The file builds paths from `$PSScriptRoot` (TST-03).
- A unit test mocks every external dependency, and nothing else (TST-20). An external dependency is
  what crosses a boundary, such as the network, the file system, the clock, or another module.
- Tests are isolated from each other and from other files. `AfterAll` or `AfterEach` restores what a
  test changes (TST-31).
- Every `Describe` block has a tag, and no tag is named `None` (TST-04).
- Files that a test creates are in `$TestDrive` (TST-03).
- The file passes when it runs alone.
