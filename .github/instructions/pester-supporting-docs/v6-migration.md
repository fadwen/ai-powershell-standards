# Pester 6 Migration Guide

This guide lists what must change when a test suite moves from Pester 5 to Pester 6. It also lists
what changed between the 6.0, 6.1, 6.2, and 6.3 releases. It supports the testing rules in
[powershell-pester.instructions.md](../powershell-pester.instructions.md), which target Pester
6.3.0.

Pester 6.0.0 was published on 2026-07-07, 6.1.0 on 2026-08-11, 6.2.0 on 2026-09-09, and 6.3.0 on
2026-12-05. The statements in this guide were measured on Pester 5.9.1, 6.0.1, 6.1.0, and 6.2.0. The
statements about the current Pester 6 were measured again on 6.3.0. The few statements that could
not be measured say so.

Do not use emoji in generated code, documentation, or test output. Use plain text and standard
ASCII characters only (STY-06, TST-07).

## Supported Platforms

Pester 6 runs on Windows PowerShell 5.1 and on PowerShell 7.4 or later. Of the PowerShell 7
versions, only 7.6 and 7.7 are supported. Support for versions 7.4 and 7.5 ended on 10-Nov-2026.
Remove them, and any older version, from CI matrices (CIC-04).

Every test file starts with the line that declares the Pester version (TST-01). A second line can
state the oldest PowerShell version that the file runs on. Pester 6 itself needs `5.1`. Write `5.1`
only in a project that declares Windows PowerShell support, because the line is such a declaration
(VER-02). In each other project, write the target of the project:

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }
#Requires -Version 5.1
```

Nothing in 6.1 or 6.2 breaks a test file that was written for 6.0. The changes in those two releases
that can affect a suite are in configuration, in shared setup files, and in a few assertion
parameters. See [Moving From 6.0 to 6.1](#moving-from-60-to-61) and
[Moving From 6.1 to 6.2](#moving-from-61-to-62). Pester 6.3 does break a test file, in the cases
listed under [Moving From 6.2 to 6.3](#moving-from-62-to-63).

## Upgrade Checklist

Items 1 to 3 fail immediately on Pester 6. The other items change behavior, and you can miss them.

1. Replace `Assert-MockCalled` and `Assert-VerifiableMock`. Pester 6 removed both commands. In a
   file that uses the Pester 6 assertions, use `Should-Invoke`. In a file that keeps the
   `Should -Be` style, use `Should -Invoke` and `Should -InvokeVerifiable` (TST-10, TST-22).
2. Remove `It -Pending`, `Set-ItResult -Pending`, and `-Focus`. Use `-Skip`, or
   `Set-ItResult -Skipped` or `-Inconclusive`. To run a selection of tests, use tags or a filter.
3. Check every `-ForEach` and `-TestCases` list that can be empty. An empty or `$null` list now
   fails discovery of the file (TST-30). Where an empty list is a correct result, TST-30 permits
   `-AllowNullOrEmptyForEach` on that block, with a comment above the block that says why. In each
   other case, correct the code that builds the list, so that the list cannot be empty.
4. Give every mock that has a `-ParameterFilter` a default mock beside it. A call that matches no
   filter no longer reaches the real command. The call throws.
5. Make every test file self-contained (TST-02). Discovery and run now happen file by file.
6. Rename any tag called `None`. It is now a reserved filter value (TST-04).
7. Review the code coverage settings. The default method changed, and Pester 6 removed the
   `CoverageGutters` format.
8. Check test and block names that contain `<`, `>`, or a backtick. Name expansion changed.
9. Look for `*.Tests.ps1` files in hidden folders. Pester now finds and runs them.
10. Replace the Pester 4 parameters of `Invoke-Pester`, such as `-Script` and `-EnableExit`, with a
    configuration object.
11. Change the CI gate so that it checks for these three things (TST-42):

    - A missing result.
    - A run in which no test passed or failed.
    - A `Result` that is not `Passed`.

    A check of `FailedCount` or `TotalCount` is not enough. The code for the three checks is in
    [Test Execution Guide](./test-execution.md#what-a-failure-looks-like).
12. Write new test files with the Pester 6 assertions (TST-10).

## Discovery and Run Happen Per File

Pester 5 discovered every file and then ran every file. Pester 6 discovers one file and runs it
before it discovers the next. The order in this table was measured with two files, A and B:

| Version | Order |
| --- | --- |
| Pester 5.9.1 | discover A, discover B, run A, run B |
| Pester 6.3.0 | discover A, run A, discover B, run B |

In a parallel run, Pester discovers and runs each file in its own runspace.

This change breaks a test file that depends on something that another test file set up. Each file
must load what its own discovery needs, such as a helper module or the data for `-ForEach` (TST-02).

```powershell
# Non-compliant: relies on another test file having imported the module
BeforeDiscovery {
    $cases = Get-ModuleTestCase
}

# Compliant: the file loads what its own discovery needs
BeforeDiscovery {
    $testsRoot = Split-Path -Path $PSScriptRoot -Parent
    $repositoryRoot = Split-Path -Path $testsRoot -Parent
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $repositoryRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $repositoryRoot -ChildPath 'ModuleName.psd1')
    }
    $cases = Get-ModuleTestCase
}
```

This change never affected run-time setup in `BeforeAll`, which works as before.

When several files need the same setup, a `Pester.BeforeContainer.ps1` file in the repository root
can contain it once. Add the first such file only when the user asks (TST-48). Pester dot-sources
that file before it discovers and runs each test file. It marks the mechanism as experimental. See
[Pester Test Structure Guide](./test-structure-guide.md#shared-setup-files).

The console output changed as well. A run prints `Running tests from <n> files.` and then one line
for each file. Pester 5 printed `Starting discovery in <n> files.`, `Discovery found <n> tests`, and
`Running tests.` A discovery-only run on Pester 6 still prints the discovery lines. Do not parse
this text. Use the result object.

## Removed Commands, Parameters, and Behavior

| Removed in Pester 6 | Replacement |
| --- | --- |
| `Assert-MockCalled` | `Should-Invoke`, or `Should -Invoke` in a file that keeps the old style |
| `Assert-VerifiableMock` | `Should-Invoke -Verifiable`, or `Should -InvokeVerifiable` |
| `It -Pending` and `Set-ItResult -Pending` | `It -Skip`, `Set-ItResult -Skipped`, or `Set-ItResult -Inconclusive` |
| The `Focus` property of a test in the result object | None |
| `CodeCoverage.OutputFormat = 'CoverageGutters'` | `JaCoCo` |
| The parameter set of `Invoke-Pester` with `-Script`, `-EnableExit`, and other Pester 4 parameters | `Invoke-Pester -Configuration` |
| A call of the real command when no mock filter matches | A default mock without `-ParameterFilter` |

`-Focus` is not a parameter of `Describe`, `Context`, or `It` in Pester 6. A file that uses it fails
discovery with `A parameter cannot be found that matches parameter name 'Focus'`. The parameter was
already absent from these commands in Pester 5.9.1.

The `JaCoCo` output now works with the Coverage Gutters extension, so that extension needs no format
of its own. This statement was not measured for this guide.

### Mocks No Longer Fall Through

In Pester 5.9.1, a call that matched no `-ParameterFilter` ran the real command. In Pester 6, such a
call throws:

```text
No mock for command 'Get-Thing' matched the call: none of the parameter filters matched, and there
is no default mock to fall back to.
```

Declare the default case as well:

```powershell
Mock -CommandName Get-Thing -MockWith { 'default' }
Mock -CommandName Get-Thing -ParameterFilter { $Name -eq 'alpha' } -MockWith { 'first' }
```

### An Empty ForEach Fails Discovery

In Pester 5.9.1, the run omitted a test with an empty `-ForEach` list and passed. In Pester 6, the
file fails discovery with `was given an empty array for -ForEach`, or with
`was given $null for -ForEach`. The option is `Run.FailOnNullOrEmptyForEach`, and
`-AllowNullOrEmptyForEach` disables it for one block (TST-30). See
[Test Data Management Guide](./test-data-guide.md#data-built-in-the-wrong-block).

## Test and Block Name Expansion

In Pester 6, Pester evaluates only the text between `<` and `>`, as a PowerShell expression. Every
other character of a name stays as written. From 6.3.0, a token that names no variable stays as
written too. Pester 6.2.0 puts `$null` in its place.

| Name | Pester 5.9.1 | Pester 6.3.0 |
| --- | --- | --- |
| `'Adds up to <($Left + $Right)>'` with 1 and 2 | `Adds up to <($Left + $Right)>` | `Adds up to 3` |
| `'Lists <Items>'` with the array 1, 2, 3 | `Lists 1 2 3` | `Lists @(1, 2, 3)` |

A backtick before `<` keeps the bracket as text, and backticks elsewhere stay as written. Pester
5.9.1 read a backtick as the start of an escape sequence when the name also contained a template:

```powershell
It 'Reports <Count> items with `backtick` text' -ForEach @(@{ Count = 1 }) {
}
# Pester 5.9.1: Reports 1 items with acktick text
# Pester 6.3.0: Reports 1 items with `backtick` text

It 'Keeps `<these brackets> as text' {
}
# Pester 6.3.0: Keeps <these brackets> as text
```

Pester does not evaluate a `$(...)` sequence in a name, in 5.9.1 or in 6.3.0.

## Configuration Changes

These options changed in comparison with Pester 5.9.1:

| Option | Change |
| --- | --- |
| `Run.Parallel`, `Run.ParallelThrottleLimit` | New, experimental |
| `Run.RepoRoot` | New, experimental |
| `Run.FailOnNullOrEmptyForEach` | New, on by default |
| `Run.Shuffle`, `Run.ShuffleSeed` | New in 6.1, experimental |
| `Run.BeforeContainer` | Existed only in 6.0 |
| `Should.DisableV5` | New |
| `Mock.Global` | New in 6.1, experimental |
| `Output.ShowTags`, `Output.CIDebugOutput` | New in 6.1 |
| `CodeCoverage.UseBreakpoints` | Default changed from `$true` to `$false` |
| `CodeCoverage.OutputFormat` | `CoverageGutters` removed. `JaCoCo` and `Cobertura` remain. |
| `CodeCoverage.ReportRoot` | New. Paths in the report are relative to it, and it defaults to `Run.RepoRoot`. |

These things exist in Pester 5.9.1 as well and did not change:

- The `NUnit3` test result format and the `Cobertura` coverage format.
- `Output.RenderMode` and `Debug.ShowStartMarkers`.
- `CodeCoverage.ExcludeTests` and `Run.SkipRemainingOnFailure`.
- The default of 75 for `CodeCoverage.CoveragePercentTarget`.

An assignment to any option of `TestResult` or `CodeCoverage` now enables that section, also when
the value is the default. Only `Enabled = $false` keeps it off
([Reports Turn On by Themselves](./pester-configuration.md#reports-turn-on-by-themselves)).

There is no `CodeCoverage.Threshold` option. The target is `CodeCoverage.CoveragePercentTarget`, and
it does not fail a run. [Pester Configuration Guide](./pester-configuration.md#option-reference)
lists every option.

## Other Changes in Short

- Pester finds and runs files in folders with the hidden attribute. Pester 5.9.1 skipped them. See
  [Pester Test Structure Guide](./test-structure-guide.md#hidden-folders-and-excluded-paths).
- `None` is a reserved tag filter value that selects tests without a tag. In a run with that filter,
  read the `Passed` count in the summary. Do not read the count of discovered tests. See
  [Pester Test Structure Guide](./test-structure-guide.md#the-reserved-tag-none).
- Test files can run in parallel with `Run.Parallel`. Unless the user asks, enable it only in the
  fast-feedback job in CI (TST-48). The name of the directive, the shape of the configuration, and
  the behavior can still change before Pester declares the option stable. See
  [Test Execution Guide](./test-execution.md#parallel-test-execution).
- Pester 6 adds the `Should-*` assertions, and the `Should -Be` style still works. New test files
  use the new assertions, and existing files keep their style. One file does not mix the two
  (TST-10). While any file uses the old style, do not set `Should.DisableV5`. See
  [Assertion Guide](./assertion-guide.md).

## Verifying the Migration

```powershell
$repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
$testRoot = Join-Path -Path $repositoryRoot -ChildPath 'Tests'
$testFiles = @(Get-ChildItem -LiteralPath $testRoot -Filter '*.Tests.ps1' -File -Recurse)

# 1. The version that is loaded
Import-Module -Name Pester -RequiredVersion 6.3.0
(Get-Module -Name Pester).Version

# 2. Commands and parameters that Pester 6 does not have
$removedPattern = 'Assert-MockCalled|Assert-VerifiableMock|-Focus\b|-Pending\b'
$testFiles |
    Select-String -Pattern $removedPattern |
    Select-Object -Property Path, LineNumber, Line

# 3. A discovery-only run: finds empty -ForEach lists and files that fail discovery
$configuration = New-PesterConfiguration
$configuration.Run.Path = $testRoot
$configuration.Run.SkipRun = $true
$configuration.Run.PassThru = $true
$result = Invoke-Pester -Configuration $configuration
$result.FailedContainers | Select-Object -Property Item, ErrorRecord

# 4. Each file alone: finds files that are not self-contained
foreach ($testFile in $testFiles) {
    $fileResult = Invoke-Pester -Path $testFile.FullName -PassThru -Output None
    if ($fileResult.Result -ne 'Passed') {
        Write-Warning "Fails when run alone: $($testFile.FullName)"
    }
}
```

Step 3 is the check with the highest value for its cost. It runs the discovery of every file, so an
empty `-ForEach` list fails there without the cost of a full run. It does not find every file that
depends on another one. These results were measured on 6.3.0 with a helper module that only the
first file imports:

- The sequential discovery-only run passed, because the discovery of the first file loaded what the
  second one needed.
- The same run failed the second file with `Run.Parallel` set.
- The second file also failed when it was discovered alone.

A file whose tests need another file at run time passes discovery in every case. Step 4 finds both
kinds.

Step 4 also reports a file that fails for another reason, so compare its list with a full run.

## Moving From 6.0 to 6.1

The differences below were measured between Pester 6.0.1 and 6.1.0.

### Check Before Upgrading

- Pester 6.1 removed `Run.BeforeContainer`. The 6.1.0 release announcement does not name the
  removal. Thus check for the option before you upgrade.

  Pester 6.0 had two ways to share setup: this option and the `Pester.BeforeContainer.ps1` file. The
  option was a script block, with no file from which to resolve a relative path. That is the reason
  for the removal. The statements about the two ways and about the reason were not measured for this
  guide.

  An assignment to the option throws
  `The property 'BeforeContainer' cannot be found on this object`. In a hashtable or `.psd1` file,
  6.1 ignores the key without a message, so search for the name. Move the script block into a
  `Pester.BeforeContainer.ps1` file.
- `Should-BeHashtable`: `-Actual` moved from position 1 to position 0. A call that passes the value
  by position can break. The change does not affect a call that pipes the value or names the
  parameter.
- `-Expected` became mandatory on `Should-NotBeString`, `Should-BeFasterThan`, and
  `Should-BeSlowerThan`.
- `Should-Throw` accepts `-Because` only by name. In 6.0, `-Because` was also the fourth positional
  parameter.
- `Should-BeEquivalent` has no `-StrictOrder` parameter in 6.0.1, 6.1.0, 6.2.0, or 6.3.0. To assert
  the order of a collection, use `Should-BeCollection`, which compares in order from 6.3.0. The
  alternative is to assert the count and then the element at each index (TST-14).

### New in 6.1

| Addition | Described in |
| --- | --- |
| `New-ShouldAssertion`, to write a custom assertion | [Custom Assertion Guide](./custom-assertions.md) |
| `Mock.Global` (experimental) | [Mocking Patterns Guide](./mocking-patterns.md) |
| `Run.Shuffle` and `Run.ShuffleSeed` (experimental) | [Test Execution Guide](./test-execution.md#shuffled-test-order) |
| `Output.ShowTags` and `Output.CIDebugOutput` | [Pester Configuration Guide](./pester-configuration.md#output) |
| `Should-BeString -NormalizeLineEnding` | [Assertion Guide](./assertion-guide.md) |
| `Should-ContainCollection -IgnoreOrder` | [Assertion Guide](./assertion-guide.md) |
| Code coverage in a parallel run | [Test Execution Guide](./test-execution.md#coverage-in-a-parallel-run) |

### Adopting the Experimental Options

`Mock.Global` and `Run.Shuffle` are off by default. Each of them can show real problems in an
existing suite, which is its purpose:

- With `Mock.Global`, a call that was not mocked before can start to reach a mock.
- `Run.Shuffle` fails tests that depend on the declared order.

Both can still change before Pester declares them stable.

`Run.Shuffle` is on in every run (TST-46). When you first enable it in an existing suite, correct
the tests that then fail. When a file must keep its declared order, put the `#pester:no-shuffle`
directive at the start of the file.

`Mock.Global` stays off unless the user asks for it (TST-48). When a suite adopts it, first enable
it in a job of its own, not for the whole suite. Correct what fails there.

### Behavior That Changed in 6.1

- Pester collects coverage in a parallel run. In 6.0.1, a run with both options warned
  `Run.Parallel does not support CodeCoverage yet` and ran sequentially.
- `Run.ExcludePath` omits a folder that is given by its full path. In 6.0.1, such an entry had no
  effect.
- Pester makes report paths absolute when the run starts, and also a relative
  `CodeCoverage.ReportRoot`. In 6.0.1, these paths behaved differently:

  - Pester resolved a relative `TestResult.OutputPath` when it wrote the report. A test that changed
    the location thus moved the report.
  - A relative `ReportRoot` stayed relative. The JaCoCo report then named the package by its full
    path.

  The configuration object that was passed in keeps the relative values in every version. The
  resolved values are in `$result.Configuration`.
- At `Normal` verbosity, the line for a passing file ends with its number of tests, for example
  `(5 tests)`. In 6.0.1, the line ended after the duration. A program that reads that line must
  accept the added field.
- Pester writes a file that fails discovery to the test result report. In 6.0.1, the file was
  missing from the report.
- A `break` or `continue` with a label that matches no loop fails its test, and the run continues.
  In 6.0.1, such a statement ended the whole run without a result.
- A skipped test with `-ForEach` gets its expanded name, for example `Skips foo`. In 6.0.1, the test
  kept the template text.
- `Should-HaveType` accepts a type name as a string, so it works for an object with a `PSTypeName`
  (TST-13). In 6.0.1, the assertion could not convert the string to a type.
- `Should-BeString` accepts `-Expected ''`. In 6.0.1, it rejected the empty string.
- When the pattern and the message are identical apart from the wildcard characters `[`, `]`, `*`,
  and `?`, `Should-Throw -ExceptionMessage` adds a hint.
- Pester shortens a complex value in a failure message, for example
  `Management.Automation.FunctionInfo{Name='Invoke-Pester'}`. On 6.0.1, the same failing test did
  not end within three minutes.

## Moving From 6.1 to 6.2

The differences below were measured between Pester 6.1.0 and 6.2.0.

### Check Before Upgrading

- Top-level code in `Pester.BeforeContainer.ps1` runs during discovery only. A setup file written
  for 6.1 no longer works, and no message says so. See
  [The Setup File Needs a BeforeAll](#the-setup-file-needs-a-beforeall).
- `Should-BeFasterThan` and `Should-BeSlowerThan` throw for a value that is neither a script block
  nor a time span. The message starts with
  `Expected a [scriptblock] to measure or a [timespan] to compare`. In 6.1, such a test passed and
  measured nothing. Pipe the script block.
- A configuration value of the wrong type throws when Pester creates the configuration, for example
  `Run.Parallel expects a bool, but got the string 'yes'`. In 6.1, Pester ignored the value.
- For a configuration key that matches no option, `Invoke-Pester` wrote a warning in 6.2, and
  `$configuration.GetUnknownKeys()` returned the keys. In 6.1, Pester ignored the key, and the
  method did not exist. In 6.3, the key is an error, and the method no longer exists. See
  [Pester Configuration Guide](./pester-configuration.md#checking-what-was-loaded).
- The message for a collection that is passed to `-Expected` names the assertion. The message reads
  `is not allowed by Should-Be`, where 6.1 wrote `is not allowed by this assertion`.
- Output written by a setup file no longer produces the warning
  `Pester received unexpected output while running tests and ignored it`.

### The Setup File Needs a BeforeAll

In 6.1, a function defined at the top level of `Pester.BeforeContainer.ps1` was available to the
tests, and a `BeforeAll` in the file had no effect. In 6.2, the file follows the same rule as a test
file. Top-level code runs during discovery, and `BeforeAll` runs before the tests.

```powershell
# Pester 6.1
. (Join-Path -Path $PSScriptRoot -ChildPath 'Tests/TestHelpers/TestHelpers.ps1')

# Pester 6.2
BeforeAll {
    . (Join-Path -Path $PSScriptRoot -ChildPath 'Tests/TestHelpers/TestHelpers.ps1')
}
```

One file cannot work for both versions. The table in
[Pester Test Structure Guide](./test-structure-guide.md#discovery-time-and-run-time) shows what
reaches the tests in 6.2, and what does not.

### A Block Can Have Several Setup Blocks

In 6.2, a block can contain more than one `BeforeAll`, `BeforeEach`, `AfterEach`, or `AfterAll`.
Setup blocks run in the order in which they are written, and teardown blocks run in the reverse
order. In 6.0 and 6.1, the second one failed discovery of the file with the message
`BeforeAll is already defined in this block`.

```powershell
Describe 'Get-User' -Tag 'Unit' {
    BeforeAll {
        $userFile = Join-Path -Path $TestDrive -ChildPath 'users.json'
    }

    BeforeAll {
        Set-Content -LiteralPath $userFile -Value '[{ "userName": "ann" }]' -Encoding ascii
    }
}
```

### New in 6.2

| Addition | Described in |
| --- | --- |
| `Pester.BeforeContainer.ps1` in any folder between the repository root and the test file. In 6.1 only the file at the root applied. | [Pester Test Structure Guide](./test-structure-guide.md#setup-for-one-folder) |
| The `#pester:no-inherit` directive | [Pester Test Structure Guide](./test-structure-guide.md#setup-for-one-folder) |
| `BeforeContainerFile` on each file in the result object | [Pester Test Structure Guide](./test-structure-guide.md#setup-for-one-folder) |
| `GetUnknownKeys()` on the configuration object. 6.3 removed it. | [Pester Configuration Guide](./pester-configuration.md#checking-what-was-loaded) |
| `Run.Parallel` on Windows PowerShell 5.1. In 6.1 it warned and ran sequentially there. | [Test Execution Guide](./test-execution.md#parallel-test-execution) |
| An error when a parallel run loses the result of a file | [Test Execution Guide](./test-execution.md#a-lost-file-is-an-error) |
| `Should-BeString` shows every region that differs, with line numbers, for a long string | [Assertion Guide](./assertion-guide.md) |

### Behavior That Changed in 6.2

- When `Run.RepoRoot` is not set, Pester finds the root from the current location when the run
  starts. In 6.1, the run used the working directory of the process, which `Set-Location` does not
  change. See [Pester Configuration Guide](./pester-configuration.md#runreporoot).
- `Run.SkipRun` applies the setup files. In 6.1, a discovery-only run skipped them. A `-ForEach`
  over data that a setup file provides then failed discovery with
  `Value can not be null or empty array`, while the full run passed.

  A test explorer, such as the one in VS Code, uses a discovery-only run to list tests. In 6.1, the
  data was thus empty there. The explorer itself was not measured for this guide.
- When a `BeforeAll` throws, Pester reports the error that the `BeforeAll` raised. In 6.1, Pester
  reported a message about a `break` or `continue` statement whose label matches no enclosing loop.
- An error written in a worker of a parallel run no longer ends the run when the caller sets
  `$ErrorActionPreference = 'Stop'`. This was measured with four files, one of which writes a
  non-terminating error in a test. Pester 6.1.0 ended the run and returned no result object, and
  6.2.0 reported all four files.
- A failure names the line that caused it. For an assertion that fails inside a helper function, the
  output adds the line of the test that called the helper. Pester 6.1 showed only the line inside
  the helper. For an error raised inside Pester, such as `Should-Invoke` for a command that does not
  exist, the output shows the line of the test. Pester 6.1 showed no location for such an error.
- When `Invoke-Pester` fails outside the tests, it keeps the exit code `-1`. This was measured for a
  run that finds no test file. After that run, `$LASTEXITCODE` is `-1` on Pester 6.2.0. Pester 6.1.0
  overwrote the value with `$null`. Before 6.2, the code could also become `0` when a plug-in failed
  after a run that otherwise passed. That case was not reproduced for this guide.
- Stack traces from the C# code of Pester itself show `/_/src/csharp/Pester/...`. In 6.1, they
  showed the path on the build agent, `D:\a\1\s\src\csharp\Pester\...`. The change also makes the
  build reproducible. That was not measured for this guide.
- `IO exception during a TestRegistry operation, retrying.` is a debug message. In 6.1, it was a
  warning, which appeared when the retry recovered. This statement comes from the source of both
  versions.
- Pester imports again on PowerShell 7.4.0 to 7.4.4. Pester 6.0.0, 6.0.1, and 6.1.0 fail there.
  Their `net8.0` assembly refers to `System.Management.Automation` 7.4.5.0, which those releases do
  not have. The error is
  `Cannot convert the "PesterConfigurationDeserializer" value of type "System.String" to type "System.Type"`.
  The assembly of 6.2.0 refers to 7.4.0.0.

  This was measured on Linux, macOS, and Windows:

  - The three earlier versions failed on 7.4.0 to 7.4.4. They imported on 7.4.5, 7.4.6, 7.4.7, and
    7.4.22.
  - Pester 6.2.0 imported and ran a test on all nine releases.

### Verifying the Upgrade to 6.2

The script uses `$repositoryRoot` as set in [Verifying the Migration](#verifying-the-migration).

```powershell
# 1. Setup files with top-level statements other than BeforeAll and AfterAll.
#    On 6.2 those statements run during discovery only.
$setupFiles = Get-ChildItem -LiteralPath $repositoryRoot -Filter 'Pester.BeforeContainer.ps1' -File -Recurse
foreach ($setupFile in $setupFiles) {
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($setupFile.FullName, [ref]$null, [ref]$null)
    $topLevel = @(
        foreach ($statement in $ast.EndBlock.Statements) {
            $isSetupBlock = $false
            if ($statement -is [System.Management.Automation.Language.PipelineAst]) {
                $first = $statement.PipelineElements[0]
                $isSetupBlock = ($first -is [System.Management.Automation.Language.CommandAst] -and
                    $first.GetCommandName() -in 'BeforeAll', 'AfterAll')
            }

            if (-not $isSetupBlock) {
                $statement
            }
        }
    )
    if ($topLevel.Count -gt 0) {
        "$($setupFile.FullName): $($topLevel.Count) top-level statement(s) run during discovery only"
    }
}

# 2. Timing assertions whose left side does not end with the closing brace of a script block.
$testFiles = Get-ChildItem -LiteralPath $repositoryRoot -Filter '*.Tests.ps1' -File -Recurse
$testFiles |
    Select-String -Pattern '[^}\s]\s*\|\s*Should-Be(Faster|Slower)Than' |
    Select-Object -Property Path, LineNumber, Line
```

Review each line that the script reports. In step 1, a statement that only discovery needs, such as
the data for a `-ForEach`, is correct at the top level. Move every other statement into `BeforeAll`.
In step 2, a `[timespan]` value on the left side is valid input. The pattern does not find a
pipeline that breaks the line after the pipe character.

To see which setup files each test file received, read `BeforeContainerFile` from the result object.
The table in [New in 6.2](#new-in-62) names the guide that describes this property.

## Moving From 6.2 to 6.3

The differences below were measured between Pester 6.2.0 and 6.3.0, under PowerShell 7.6 and
Windows PowerShell 5.1.

### What Can Break a Test Suite

- `Should-BeCollection` compares the items in order. `1, 2, 3 | Should-BeCollection @(3, 2, 1)`
  passed on 6.2.0 and fails on 6.3.0. Where the source has no defined order, pass the new
  `-IgnoreOrder` (TST-14).
- A configuration key that matches no option is an error when Pester creates the configuration. This
  applies to `New-PesterConfiguration -Hashtable`, to a cast to `[PesterConfiguration]`, and to
  `Invoke-Pester -Configuration` with a hashtable. One error lists every problem. A settings file
  stops the run when it has a misspelled key, or a key that older guidance names, such as
  `CodeCoverage.Threshold`.

  `GetUnknownKeys()` no longer exists, so a script that calls it fails. Remove the call. See
  [Pester Configuration Guide](./pester-configuration.md#checking-what-was-loaded).
- When the call of a .NET method is in the script block itself, `Should-Throw -ExceptionType` and
  `-ExceptionMessage` compare the exception that the method raised. Pester 6.2.0 compared the
  `MethodInvocationException` around it. A failure that comes through an advanced function still
  arrives wrapped on both versions, unless a bare `throw` passed it on. The other cases are under
  [Errors](./assertion-guide.md#errors).
- Several assertions are stricter:

  - `Should-All` and `Should-Any` fail for an empty filter. They judge the result of the filter as
    PowerShell judges a condition, so `{ 0 }` and `{ '' }` fail.
  - `Should-HaveType` and `Should-NotHaveType` reject an expected value that is neither a type nor a
    type name.
  - `Should-BeAfter` and `Should-BeBefore` need a date on both sides.
  - A time string such as `'5s'` must match as a whole: `'1 week ago'` and `'1sfoo'` are errors.
- `Should-BeFasterThan` and `Should-BeSlowerThan` no longer write the output of the script block
  that they measure. `Should-Throw -AllowNonTerminatingError` returns only the error that was
  thrown.
- A mock assertion written directly in a `Describe` or `Context` body fails discovery of the file.
  On 6.2.0 `Should -InvokeVerifiable` and `Should-Invoke -Verifiable` passed there without a
  message.
- A seed gives another order than it did on 6.2.0, so a seed recorded before the update does not
  replay its failure. Each file now has its own generator. A seed thus gives a file the same order
  in a sequential run, in a parallel run, and when the file runs alone.
- Pester 6.3.0 does not import into a session that has Pester 4 or older loaded. That includes the
  Pester 3.4.0 that is part of Windows. Pester 6.2.0 loaded beside such a version.

### Behavior That Changed in 6.3

- An empty `-ForEach` fails discovery with `was given an empty array for -ForEach`, and a `$null`
  one with `was given $null for -ForEach`. 6.2.0 wrote `Value can not be null or empty array` for
  both.
- A token in a test name that names no variable stays as written, where 6.2.0 wrote `$null`. Pester
  writes a value of the type `[version]` or `[uri]`, and a custom object, as its text. Pester 6.2.0
  wrote the name of the type.
- A failed `Should-Invoke` lists each call with the file and line that made the call. 6.2.0 named
  the line of the `Mock` statement.
- The mocked command, called by its name in the body of a mock that has no `-ModuleName`, is the
  real command. On 6.2.0 the call reached the mock again and ended with a call depth overflow.
- For a verifiable mock that an inner block overrides, Pester no longer requires a call.
- Pester finds the repository root where `.git` is a file, as in a worktree or a submodule. It
  resolves a relative `Run.RepoRoot` against the current location.
- In a parallel run, a warning that a test writes appears once, where 6.2.0 printed it twice. The
  workers take the preference variables of the caller.
- In a JUnitXml report, `classname` is the path of the blocks. A new `file` attribute contains the
  path of the test file relative to the repository root. Pester 6.2.0 put the full path of the file
  in `classname`. Some tests are directly in a block that also has child blocks. An NUnitXml report
  puts such a test in a suite of its own.
- `Invoke-Pester` no longer overwrites the variables `$p` and `$d` of its caller.

### New in 6.3

- `Should-BeCollection -IgnoreOrder`.
- `-Because` on `It`, `Describe`, and `Context`, which gives a skipped test or block its reason.
- `Mock -Aggregate`. It was not measured for this guide.
