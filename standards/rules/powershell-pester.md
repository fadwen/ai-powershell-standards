# PowerShell testing with Pester

These rules apply to test files (`*.Tests.ps1`) and to the helper scripts in a `Tests` folder. They
target Pester 6.3.0, which runs on PowerShell 7 and Windows PowerShell 5.1. Longer guides for
specific topics are listed at the end.

## Rules

### Files

- **TST-01** A test file is named after the file it tests, `<FileName>.Tests.ps1`, and starts with
  `#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }`.
- **TST-02** Every test file is self-contained. It loads the code under test in its own top-level
  `BeforeAll`. It builds the data for `-ForEach` in `BeforeDiscovery`.
- **TST-03** Build paths from `$PSScriptRoot`. Files that a test creates go in `$TestDrive`.
- **TST-04** Tag every `Describe` block. Use consistent tags. The first is the test type, such as
  `Unit` or `Integration`. The second is the category within that type, as in
  `-Tag 'Unit', 'Public'`. Pester reserves `None`, so you MUST NOT use it as a tag.
- **TST-05** Import a module under test only when the copy under test is not the only copy loaded.
  Do not remove the module afterwards. Identify the copy by the folder that it was loaded from, not
  by its name. Before the import, remove every other copy. Only the module's contract test imports
  it with `-Force`.
- **TST-06** The tests of a function SHOULD have the standard structure: one `Describe` named after
  the function, with the contexts `Parameter Validation`, `Core Functionality`, `Error Handling`,
  and `Performance Requirements`.
- **TST-07** Test code and test output MUST be ASCII: no emoji in a test name, a `-Because` reason,
  or anything else that a test writes (STY-06).

### Assertions

- **TST-10** In a new test file, use the Pester 6 assertions (`Should-Be`, `Should-Throw`). In an
  existing file, keep the style that it already uses. One file MUST NOT mix the two styles.
- **TST-11** Every `It` block MUST contain at least one assertion that fails when the behavior is
  wrong. When a specific value is known, an assertion that the result is not null is not enough.
- **TST-12** Before you read a result by index, assert the number of results. Use `Should-All`
  instead of assertions inside a `foreach` loop. An empty result then cannot pass.
- **TST-13** Assert a type with `Should-HaveType`. Do not compare `.GetType().Name` with a string.
  For a custom object, give its type name: `Should-HaveType '<TypeName>'`. You MUST NOT use
  `Should-HaveType ([PSCustomObject])`. It passes for any value.
- **TST-14** `Should-BeCollection` compares the items in order, from Pester 6.3.0. When the source
  has no defined order, pass `-IgnoreOrder`. Pester 6.2.0 does not check order. There, assert the
  count and then the element at each index.
- **TST-15** Assert an expected failure with `Should-Throw`. Give the exception type, or the error
  ID where the code defines one. For a failed .NET method call, the type depends on how the error
  reaches `Should-Throw`. When that is not certain, assert the message or the error ID. A message
  pattern needs wildcards: `-ExceptionMessage '*not found*'`.
- **TST-16** There is no `Should-NotThrow`. To assert that a command does not fail, call it with
  `-ErrorAction Stop`. Any error then fails the test. Without `-ErrorAction Stop`, a non-terminating
  error does not fail the test.
- **TST-17** To assert a non-terminating error, call the command with `-ErrorAction Continue` and
  merge the error stream (`2>&1`). Then count the `ErrorRecord` objects.
- **TST-18** Before you commit a new test, run it once against the fault. Remove or change the guarded
  line, or restore the old code. Make sure that the test fails for the reason that its name gives. You
  MUST do this for these tests:

  - A test that guards a fix or a rule.
  - A contract test, once for each part of its rule.

  You SHOULD do it for any other new test.
- **TST-19** A test of a path on which the command reports an error and continues passes
  `-ErrorAction Continue` to the command under test. Where the test asserts the throw, it passes
  `-ErrorAction Stop`. A test MUST NOT pass `-ErrorAction SilentlyContinue` or `Ignore` to the
  command under test. The one exception is a test of what a caller who asked for silence sees.
  Record that exception as DOC-22 says.

### Mocks

- **TST-20** Mock only what crosses a boundary: network, file system, clock, other modules. A test
  MUST NOT mock the function under test. Mock a helper in the same module only when the helper is
  itself the boundary. A unit test file for a module also mocks `Write-Verbose` and
  `Write-Information` at module level.
- **TST-21** A mock for a command that a module calls MUST name the module with `Mock -ModuleName`,
  or be declared inside `InModuleScope`. Run assertions against private functions and module classes
  inside `InModuleScope`.
- **TST-22** Assert calls with `Should-Invoke -Times <n> -Exactly`. A count with `-ParameterFilter`
  says nothing about the calls that do not match. Where no other call is permitted, count with
  `-ExclusiveFilter`. `Assert-MockCalled` was removed in Pester 6.
- **TST-23** When setup code depends on a mock, define the mock in an enclosing `BeforeAll`. Assert
  a call that was made in `BeforeAll` with `Should-Invoke -Scope Context`.
- **TST-24** Keep mocks isolated between tests. Each `Context` declares the mocks that its tests
  call in its own `BeforeEach`. When two groups of mocks serve different tests, use separate
  `Context` blocks, not several `BeforeEach` blocks in one.

### Test data

- **TST-30** Pass cases with `-ForEach` as hashtables. The list MUST NOT be empty or `$null`. The
  exception is a block for which an empty list is a correct result. Pass `-AllowNullOrEmptyForEach`
  on that block. A security test MUST NOT have that switch. A key MUST NOT have the name of an
  automatic variable, such as `Input` or `Args`.
- **TST-31** Tests MUST NOT depend on each other, on execution order, on the real network, or on the
  current time. When time matters, mock `Get-Date`. Restore anything that the test changes.

### Coverage and CI

- **TST-40** Tests cover at least 80% of shipped code, as Pester's `CoveragePercent` reports it, and
  CI fails below that.
- **TST-41** Cover the contract, not only the lines:

  - Each parameter set.
  - Each documented output.
  - Each validation failure.
  - Each error path.
  - Both outcomes of a `Test-` function.

  When a function works on several items and continues past a failed one, test that path under
  `Continue` and `Stop`. Under both, assert what was done for the items and what state the function
  keeps.
- **TST-42** CI fails when the Pester result is not `Passed` or when no tests ran. A check of
  `FailedCount` alone misses a failed `BeforeAll` or `AfterAll` and a file that failed discovery.
- **TST-43** Unit tests are mandatory. These tests are also required:

  - Integration tests, for code that has external dependencies.
  - Performance tests, for a function that processes more than 100 items. They validate timing and
    memory use.
  - Security tests, for credential handling and input validation. They cover input sanitization and
    credential handling.

  A test of an injection attempt also asserts that the input did not run.
- **TST-44** For every parameter that accepts pipeline input, test both the piped call and the call
  by parameter. Pipe what the real upstream command returns.
- **TST-45** Every usage example in the README and in help has a test that runs it as written.
- **TST-46** Every test run uses `Run.Shuffle`, on a developer's computer and in CI, and puts the
  seed in the failure message. Only performance tests keep their declared order.
- **TST-47** The unit tests run in less than 30 seconds in total, and the integration tests in less
  than 5 minutes.
- **TST-48** Unless the user asks, do not enable `Run.Parallel` or `Mock.Global`, or add a
  `Pester.BeforeContainer.ps1` file. The fast-feedback job in CI can use `Run.Parallel`.

## Notes and examples

The full measurements for TST-05, TST-11, TST-14, TST-15, TST-18, TST-19, TST-22, TST-40, and TST-46 are in
`.github/instructions/powershell-evidence/powershell-pester.md`. Read that file to check or dispute
a statement. You do not need it to apply a rule.

### A complete test file

The function under test is the template in the core instructions.

<!-- include: standards/examples/Get-ConfigValue.Tests.ps1 -->

The sample passes on Pester 6.3.0 under PowerShell 7.6 and Windows PowerShell 5.1.

### Loading the code under test (TST-02, TST-03, TST-21)

For a standalone function file, dot-source it as the file above does. For a module, import the
manifest and name the module in mocks:

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeAll {
    $moduleRoot = Split-Path -Path $PSScriptRoot -Parent
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $moduleRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $moduleRoot -ChildPath 'ModuleName.psd1')
    }
}

Describe 'Get-Thing' -Tag 'Unit', 'Public' {
    It 'Asks the service once for each name' {
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith {
            [PSCustomObject]@{ name = 'alpha'; state = 'ready' }
        }

        $result = Get-Thing -Name 'alpha'

        $result.State | Should-Be 'ready'
        Should-Invoke -CommandName Invoke-RestMethod -ModuleName ModuleName -Times 1 -Exactly
    }
}
```

A mock that is declared without `-ModuleName` replaces the command only for calls from the test
file. A call inside the module still reaches the real command. The exception is a mock that is
declared inside `InModuleScope`, which applies inside that module. `InModuleScope` is also how a
test reaches a class that the module defines. A test file that imports the module does not see the
type.

A mock of a native executable reports its exit code with `$global:LASTEXITCODE = 3`. An assignment
to `$LASTEXITCODE` without the scope creates a local variable that the code under test never reads.

**TST-05.** Self-contained does not mean imported again. `Import-Module -Force` in every `BeforeAll`
and `Remove-Module` in every `AfterAll` reloads the module once for each file. The contract test,
which asserts what a newly imported module looks like, is the one file that passes `-Force`.

Two consequences follow. The next file sees the state that one file leaves in module scope. The
shuffled run in TST-46 exists to find a test that depends on it. An interactive session also keeps
the code that it loaded. Thus, after you change the module, import it once with `-Force`. You can
also run the tests in a new process, as CI does.

The guard checks two things: that one copy is loaded, and that its `ModuleBase`, the folder that it
came from, is the folder under test. A check of the name alone,
`if (-not (Get-Module -Name ModuleName))`, accepts any copy. With an installed release of the module
loaded, the tests then run the installed code. A guard that only looks for the source among the
loaded copies accepts a second copy beside it. With two copies loaded, `Mock -ModuleName` and
`InModuleScope` end with an error that says so. The guard above leaves one copy loaded in each of
these cases.

The guard makes a test file run the copy beside it, whatever was imported before the run. A CI
pipeline that imports a staged or built copy and then runs these tests therefore tests the source.
The guard removes the staged copy, and it writes no message. The staged copy has its own check, the
import in a new process of MOD-11.

In some projects, the tests are meant to run the staged copy. Such a project sets `$moduleRoot` to
the folder of that copy in the test files. The value can come from an environment variable that the
CI pipeline sets. The choice is then written where the tests are.

**TST-22.** `-ParameterFilter` counts the calls that match it and ignores the rest. With
`-ExclusiveFilter` in its place, the assertion fails when another call was made, and names the call
that did not match. The sample under TST-19 counts that way.

**TST-23.** A `BeforeAll` in a `Context` runs before any `BeforeEach`. While that `BeforeAll` runs,
a mock from the parent's `BeforeEach` is thus not active, and the real command runs. Unless a scope
is given, `Should-Invoke` counts only the calls made inside the current `It`. Both were measured on
Pester 6.3.0. Keep `BeforeEach` for mocks that only the tests themselves call (TST-24).

```powershell
Describe 'Get-ServerHealth' -Tag 'Unit', 'Public' {
    BeforeAll {
        Mock -CommandName Get-CimInstance -ModuleName ModuleName -MockWith {
            [PSCustomObject]@{ FreePhysicalMemory = 4GB }
        }
    }

    Context 'When one server is queried for the whole context' {
        BeforeAll {
            $health = Get-ServerHealth -ComputerName 'server01.example.com'
        }

        It 'Queries the server once' {
            $health | Should-NotBeNull
            Should-Invoke -CommandName Get-CimInstance -ModuleName ModuleName -Times 1 -Exactly -Scope Context
        }
    }
}
```

`Split-Path` and a two-argument `Join-Path` also work on Windows PowerShell 5.1. So does a path that
is written as one string, `"$PSScriptRoot/../../ModuleName.psd1"`. `Join-Path` with several child
paths fails there.

### Assertions that cannot pass by accident (TST-11 to TST-17)

Each statement was measured on Pester 6.3.0.

| Assertion | Behavior |
| --- | --- |
| `5 \| Should-HaveType ([PSCustomObject])` | Passes. Every piped value is wrapped, so this shows nothing. |
| `$widget \| Should-HaveType 'Contoso.Widget'` | Passes only when that is the object's type name. |
| `$widget.PSTypeName \| Should-Be 'Contoso.Widget'` | Always fails. `PSTypeName` is not a property. |
| `1, 2, 3 \| Should-BeCollection @(3, 2, 1)` | Fails. The items are compared in order. |
| `1, 2, 3 \| Should-BeCollection -Count 3` | Passes. Use this before you read a result by index. |
| `@() \| Should-All { $_ -gt 0 }` | Fails. An empty input cannot pass. |
| `@() \| Should-NotBeNull` | Fails. |
| `{ throw 'a b c' } \| Should-Throw -ExceptionMessage 'b'` | Fails. The pattern must match the whole message. |
| `{ throw 'a b c' } \| Should-Throw -ExceptionMessage '*b*'` | Passes. |
| `$text \| Should-BeString $expected -CaseSensitive` | Passes when only a soft hyphen differs. Also compare exact text ordinally (STY-24). |

In CI, install Pester at a fixed version (CIC-02). An install without a fixed version can change
what a test means (TST-14).

For a typed array, pass the value with `-Actual` so that the pipeline does not unroll it:

```powershell
Should-HaveType -Actual $result.Names -Expected ([string[]])
```

`-ErrorVariable` can contain more than one record for a single failure. Thus count the records from
the merged stream, as the complete test file does (TST-17).

Pass `-ErrorAction Continue` on a call that is expected to write a non-terminating error (TST-17).
Without `-ErrorAction Continue`, the outcome depends on `$ErrorActionPreference` in the session that
runs the tests. GitHub Actions sets that to `Stop` for `pwsh` steps, which turns the error into a
terminating one. The test then fails in CI and passes on a developer's computer.

`Should-Throw -ExceptionType` compares the outer exception, and PowerShell wraps the failure of a
.NET method call in a `MethodInvocationException`. When the failure comes through an advanced
function or a `throw $_`, assert that type. A `[Parameter()]` attribute makes a function advanced
too. Otherwise, and after a bare `throw` in the `catch` around the call, Pester 6.3.0 compares the
exception that the method raised. When the path is not certain, assert the message or the error ID
(TST-15).

`Should-Throw -FullyQualifiedErrorId` compares the whole ID with `-like`. A comma and the command
name follow the ID that a function gives its `ErrorRecord`. Thus write
`'ConfigValueNotFound,Get-ConfigValue'` or `'ConfigValueNotFound,*'`, not `'ConfigValueNotFound'`.

`Should-Throw` runs its script block with the error preference `Stop`. A non-terminating error from
a cmdlet (a compiled command), or from a function that the test file defines, thus counts as thrown.
A function in a module does not see that preference. Its non-terminating error counts only where the
session preference is `Stop`, so the same test passes in CI and fails on a developer's computer.
When a test asserts that a module function throws, pass `-ErrorAction Stop` inside the script block
(TST-19). With `-AllowNonTerminatingError`, only a terminating error passes.

### Running a test against the fault (TST-18)

A test for a fix is written when the code is already correct, so the test only passes at first. When
such a test cannot fail, the usual cause is a mock, a preference, or an argument on the call. The
guarded path then does not run. For example, Pester runs a test file without strict mode unless its
`BeforeAll` sets it. A test for a function that disables strict mode then passes with that line
removed.

```powershell
$sourcePath = Join-Path -Path $PSScriptRoot -ChildPath 'Public/Get-Total.ps1'
$testPath = Join-Path -Path $PSScriptRoot -ChildPath 'Tests/Get-Total.Tests.ps1'
$originalBytes = [System.IO.File]::ReadAllBytes($sourcePath)
# Latin-1 gives every byte one character, so the changed copy keeps the encoding, the byte
# order mark, and the line endings of the file.
$latin1 = [System.Text.Encoding]::GetEncoding(28591)
try {
    $original = $latin1.GetString($originalBytes)
    $mutated = $original.Replace('Set-StrictMode -Off', '')
    if ([string]::Equals($mutated, $original, [System.StringComparison]::Ordinal)) {
        throw 'The mutation changed nothing.'
    }

    [System.IO.File]::WriteAllBytes($sourcePath, $latin1.GetBytes($mutated))
    # A new process, because this session keeps the code that it has loaded (TST-05). The path
    # is an argument of the script block, so it is never part of the command text (SEC-10).
    & pwsh -NoProfile -Command { Invoke-Pester -Path $args[0] } -args $testPath
} finally {
    [System.IO.File]::WriteAllBytes($sourcePath, $originalBytes)
}
```

The restore is in `finally`, because a failing run can throw before a restore that comes after it.
The sample changes and restores the file as bytes. The changed copy and the restored file thus keep
the encoding, the byte order mark, and the line endings. Code that reads the file as text can write
it back without its byte order mark. Windows PowerShell 5.1 then reads the file in the ANSI code
page (STY-36). The test can then fail for a reason that is not the missing line.

The sample works only when the text that you remove is ASCII and the file uses UTF-8 or a
single-byte code page. Change a UTF-16 file in a separate worktree. That is the alternative for any
file: make the change there, run the test, and remove the worktree.

With the path written into the text of the command, an apostrophe in it ends the child with a parse
error and no test runs.

Make the run on a PowerShell version that the project's CI runs. A test that can fail only on a
version that no job runs guards nothing there. When the guarded behavior differs between the
versions that the project declares, make the run on each of them.

Read the output of the run. The test must fail, and with a message that the missing line explains. A
run that fails for another reason, or that runs no test, shows nothing about the test. The exit code
does not show this: the `pwsh -Command` call ends with exit code 0 after a failed test. `-Command`
ends with the success of its last statement, and `Invoke-Pester` returns without an error.

For a contract test, which guards a rule with several parts, make one change for each part. When you
can remove a part without a failure, that part has no case.

### A failure path under both preferences (TST-19, TST-41)

Under a session preference of `Stop`, which GitHub Actions sets, a non-terminating error from the
command under test fails the test. `-ErrorAction SilentlyContinue` on the call is the shortest way
to make that stop, but it hides what the test is there to see. A function that reports a failed item
also behaves in two ways. It continues for a caller that lets it, and it ends at the report for a
caller that asked to stop (ERR-17). One test shows one of them.

`New-Account` calls `Add-AccountRecord` for each name. When that fails, it calls
`Remove-PartialAccount` for the name and reports the error.

```powershell
Context 'Error Handling' {
    BeforeEach {
        Mock -CommandName Add-AccountRecord
        Mock -CommandName Add-AccountRecord -ParameterFilter { $Name -eq 'beta' } -MockWith {
            throw 'The directory refused the account.'
        }
        Mock -CommandName Remove-PartialAccount
    }

    It 'Goes on past the failed account for a caller that lets it' {
        $output = New-Account -Name 'alpha', 'beta', 'gamma' -ErrorAction Continue 2>&1
        $errors = @($output | Where-Object { $_ -is [System.Management.Automation.ErrorRecord] })
        $names = @($output | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })

        $errors | Should-BeCollection -Count 1
        $names | Should-BeCollection @('alpha', 'gamma')
        Should-Invoke -CommandName Remove-PartialAccount -Times 1 -Exactly -ExclusiveFilter { $Name -eq 'beta' }
    }

    It 'Removes what the failed account left behind for a caller that asked to stop' {
        { New-Account -Name 'alpha', 'beta', 'gamma' -ErrorAction Stop } |
            Should-Throw -ExceptionMessage '*refused the account*'

        Should-Invoke -CommandName Remove-PartialAccount -Times 1 -Exactly -ExclusiveFilter { $Name -eq 'beta' }
        Should-Invoke -CommandName Add-AccountRecord -Times 0 -Exactly -ParameterFilter { $Name -eq 'gamma' }
    }
}
```

Under `Stop`, the call throws, so there is no return value to assert. The assertions are on the
mocks and on the state that the function keeps. They include that the next item was not started.

The one test that passes `SilentlyContinue` on purpose asserts what a caller who asked for silence
receives. A comment in the form of DOC-22 records that above the statement that makes the call. A
test under `Continue` is beside that test:

```powershell
It 'Gives a caller who asked for silence nothing on any stream' {
    # Exception to TST-19: this test asserts what a silent caller receives. The test above
    # sees the error.
    $output = @(New-Account -Name 'beta' -ErrorAction SilentlyContinue *>&1)

    $output.Count | Should-Be 0
}
```

`Tools/Test-StandardsCompliance.ps1` reports a silent call of the command or script that a test file
is named after, and lists a recorded one with its reason. It reads the call as it is written. A call
through a wrapper function, or a preference that is not written on the call, needs a reader.

### Pipeline input and documented examples (TST-44, TST-45)

```powershell
It 'Gives the same summary for piped input and for an array argument' {
    $lengths = 10, 20, 30

    $piped = @($lengths | Get-SizeSummary)
    $byParameter = @(Get-SizeSummary -Length $lengths)

    $piped | Should-BeCollection -Count 1
    $piped[0].Total | Should-Be $byParameter[0].Total
}
```

The call by parameter passes also when the function does not collect its input (FUN-25). Only the
piped call shows that it does. A usage example in the README or in help is an untested claim until a
test runs it as written.

### Test data (TST-30)

```powershell
BeforeDiscovery {
    $cases = @(
        @{ Text = 'alpha'; Expected = 'ALPHA' }
        @{ Text = 'beta'; Expected = 'BETA' }
    )
}

Describe 'ConvertTo-UpperText' -Tag 'Unit', 'Public' {
    It 'Converts <Text> to <Expected>' -ForEach $cases {
        ConvertTo-UpperText -Text $Text | Should-Be $Expected
    }
}
```

Each key becomes a variable inside the `It` block. A `-ForEach` value that is empty or `$null` fails
discovery in Pester 6. With `-AllowNullOrEmptyForEach` on a block, an empty list makes no test, and
the result stays `Passed`. A security test must fail there instead.

### The CI gate (TST-40, TST-42)

```powershell
Import-Module -Name Pester -RequiredVersion 6.3.0

$configuration = New-PesterConfiguration
$configuration.Run.Path = './Tests'
$configuration.Run.PassThru = $true
$configuration.Run.Shuffle = $true
$configuration.CodeCoverage.Enabled = $true
$configuration.CodeCoverage.Path = './Public', './Private'
$configuration.CodeCoverage.CoveragePercentTarget = 80

$result = Invoke-Pester -Configuration $configuration

# TotalCount also counts the tests that a filter left out and the tests that were skipped.
if ($null -eq $result -or $result.PassedCount + $result.FailedCount -eq 0) {
    throw 'Pester ran no tests.'
}

if ($result.Result -ne 'Passed') {
    $counts = $result.FailedCount, $result.FailedBlocksCount, $result.FailedContainersCount
    $summary = 'Failed tests: {0}. Failed blocks: {1}. Failed files: {2}.' -f $counts
    $seed = $result.Configuration.Run.ShuffleSeed.Value
    throw "Pester result is '$($result.Result)'. $summary Replay with Run.ShuffleSeed = $seed."
}

$coverage = [math]::Round($result.CodeCoverage.CoveragePercent, 2)
$target = $result.CodeCoverage.CoveragePercentTarget
if ($coverage -lt $target) {
    foreach ($file in $result.CodeCoverage.CommandsMissed | Group-Object -Property File) {
        Write-Warning "$($file.Name): $($file.Count) uncovered command(s)"
    }
    throw "Code coverage is $coverage percent. The minimum is $target."
}
```

`CodeCoverage.CoveragePercentTarget` only sets the figure that Pester reports against. It does not
fail the run, so the script compares the percentage with it and lists the uncovered commands of each
file. When Pester 6.3.0 finds no test files, it reports an error and returns nothing. That is why
the script checks for `$null` first.

`CoveragePercent` is the share of commands that ran, not of lines. A line that contains several
commands counts once for each of them.

Every entry of `CodeCoverage.Path` must name something that exists. When one entry names nothing,
Pester 6.3.0 writes an error that names the path and reports 0 percent for the whole run. The result
is still `Passed`, so a project without a coverage gate can miss it.

### Pester 6 specifics

- From Pester 6.2, a second `BeforeAll`, `BeforeEach`, `AfterAll`, or `AfterEach` in one block is
  permitted. Pester 6.1 reports it as an error. Setup blocks run in the order in which they are
  written, and teardown blocks in reverse. Thus group setup by what it sets up. Do not merge
  unrelated work into one block.
- Pester 6.3.0 marks `Run.Parallel`, `Mock.Global`, and shared setup in `Pester.BeforeContainer.ps1`
  files as experimental (TST-48). TST-02 keeps each test file self-contained. When many test files
  repeat the same setup, propose a `Pester.BeforeContainer.ps1` file to the user.
- The exception for `Run.Parallel` is the fast-feedback job of the CI workflow in
  `.github/instructions/pester-supporting-docs/cicd-integration.md`. That job runs the unit tests in
  parallel without coverage. A second, sequential job has the coverage gate.
- `Run.Shuffle` is marked experimental too, and is the exception (TST-46). It randomizes the order
  of files, blocks, and tests, which exposes a test that passes only after another one ran. Leave
  `Run.ShuffleSeed` at `0` for a new seed on each run. To replay a failure, set it to the seed in
  the message. A file opts out with a `#pester:no-shuffle` comment.
- `Run.Parallel`, `Run.Shuffle`, and `Mock.Global` are set for a whole run, not for one file. The
  only per-file controls are the `#pester:no-parallel` and `#pester:no-shuffle` comments.
- While any test file still uses the `Should -Be` style, do not set `Should.DisableV5`.
- Removed in Pester 6: `Assert-MockCalled`, `Assert-VerifiableMock`, `It -Pending`, and
  `Set-ItResult -Pending`. Use `Should-Invoke`, and `It -Skip` or `Set-ItResult -Skipped`.

### Further reading

These guides are reference material. They are not loaded automatically. Open the one that matches
the task. They are in `.github/instructions/pester-supporting-docs/`.

| Topic | File |
| --- | --- |
| Assertion reference | `assertion-guide.md` |
| Mocking patterns | `mocking-patterns.md` |
| Test layout and tagging | `test-structure-guide.md` |
| Test data | `test-data-guide.md` |
| Configuration options | `pester-configuration.md` |
| Running tests | `test-execution.md` |
| CI integration | `cicd-integration.md` |
| Custom assertions | `custom-assertions.md` |
| Migrating from Pester 5 | `v6-migration.md` |
| Unit, integration, performance, and security templates | `unit-test-template.md` and the three files beside it |
