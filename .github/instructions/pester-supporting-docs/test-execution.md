# Test Execution Guide

This guide covers how to run tests and how to read the result. It also covers the two experimental
run modes, parallel and shuffled. It supports rules TST-40 to TST-42 in
[powershell-pester.instructions.md](../powershell-pester.instructions.md). The behavior described
here was measured on Pester 6.3.0 under PowerShell 7.6 and Windows PowerShell 5.1.

Do not use emoji in generated code, in documentation, or in test output. Use plain text and ASCII
characters only (STY-06, TST-07).

## Loading the Right Pester Version

A test file declares the minimum version with `#Requires` (TST-01). That line does not choose
between installed versions, and Windows PowerShell 5.1 includes Pester 3.4.0. Install the version
that the standards target. Before a run, import exactly that version:

```powershell
Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository
Import-Module -Name Pester -RequiredVersion 6.3.0
```

## Running Tests

```powershell
# Every test file under a folder
Invoke-Pester -Path ./Tests

# One file, listing every test
Invoke-Pester -Path ./Tests/Unit/Get-ServerHealth.Tests.ps1 -Output Detailed

# By tag
Invoke-Pester -Path ./Tests -TagFilter 'Unit'
Invoke-Pester -Path ./Tests -ExcludeTagFilter 'Integration', 'Slow'

# By name, with wildcards
Invoke-Pester -Path ./Tests -FullNameFilter '*Get-ServerHealth*'
```

`-Output` takes `None`, `Normal`, `Detailed`, or `Diagnostic`. It also accepts `Minimal`, which
Pester 6 treats as `Normal`.

For coverage, reports, or any other option, pass a configuration object. See
[Pester Configuration Guide](./pester-configuration.md). To run exactly what CI runs, call the
script that CI calls. That is the [runner script](#the-test-runner-script) below, or the gate script
in [CI/CD Integration Guide](./cicd-integration.md#the-gate-script).

### Console Output

A run in which every test passes prints one banner, one line for each test file, and one summary. A
file with a failed test has no line of its own. Instead, Pester prints each failed test with its
message ([Output](./pester-configuration.md#output)).

```text
Running tests from 4 files.
[+] C:\repo\Tests\Unit\Get-ServerHealth.Tests.ps1 638ms (5 tests)
Tests completed in 1.2s
Tests Passed: 20, Failed: 0, Skipped: 0, Inconclusive: 0, NotRun: 0
```

A discovery-only run (`Run.SkipRun`) prints `Starting discovery in 4 files.`,
`Discovery found 20 tests in 39ms.`, and `Test run was skipped.` instead.

Do not read results from this text. Set `Run.PassThru`. Then use the result object.

## The Test Runner Script

Keep one standard script, `Tests/Invoke-Tests.ps1`, so that tests run the same way on every computer
and in CI. The script takes the type of test and the environment. It does these things:

- It loads the configuration files of
  [Pester Configuration Guide](./pester-configuration.md#settings-for-each-environment).
- It prints a summary.
- It writes the reports.
- It applies the gate.

The script writes its summary with `Write-Host`, in color (ERR-31). It writes the commands for the CI
system that way too. It thus has a suppression of `PSAvoidUsingWriteHost` with a justification
(DOC-23). Without the suppression, a gate that fails for each finding of PSScriptAnalyzer fails for
the script.

Keep the script, its helper file, and the settings files in the `Tests` folder.
[Pester Test Structure Guide](./test-structure-guide.md#test-directory-layout) shows the layout. A
`build` folder beside `Tests` is the alternative. Both are one level below the repository root, so
the script is the same in either folder.

```powershell
#requires -Version 7.6

<#
.SYNOPSIS
Runs the Pester tests of one type and applies the quality gate.

.DESCRIPTION
Loads the Pester configuration of the environment, selects the tests of the requested type, runs
them, and prints a summary. Writes a test result report and a metrics file, and on request a
coverage report and an HTML report. Throws when no tests ran, when the Pester result is not
'Passed', or when code coverage is below the configured target. With PassThru the result object is
returned and the last two checks are left to the caller.

.PARAMETER TestType
Tests to run: Unit, Integration, Performance, Security, or All.

.PARAMETER Environment
Environment whose configuration file is merged over the standard file.

.PARAMETER OutputPath
Folder that receives the reports. The default is Tests/Results in the repository.

.PARAMETER CodeCoverage
Measures code coverage and applies the coverage gate.

.PARAMETER PassThru
Returns the Pester result object.

.PARAMETER ShowReport
Writes an HTML report of the run.

.PARAMETER Tag
Tags to run in place of the tag of the test type. A test that has any one of the tags runs, and
the folder of the test type still limits the run.

.PARAMETER ExcludeTag
Tags to leave out.

.PARAMETER Parallel
Experimental. Runs test files at the same time. Ignored for performance and integration tests.

.PARAMETER ThrottleLimit
Number of files to run at once in a parallel run. 0 uses every processor.

.PARAMETER NoShuffle
Runs the tests in their declared order. Without it every run is shuffled, except a run of
performance tests: files, blocks, and tests run in a random order. Experimental in Pester.

.PARAMETER ShuffleSeed
Seed of an earlier shuffled run, to repeat its order. 0 picks a new seed and prints it.

.EXAMPLE
./Tests/Invoke-Tests.ps1 -TestType Unit

Runs the unit tests with the development configuration.

.EXAMPLE
./Tests/Invoke-Tests.ps1 -TestType Unit -Environment CI -CodeCoverage

Runs the unit tests as CI does, in a shuffled order, with the coverage gate.

.EXAMPLE
./Tests/Invoke-Tests.ps1 -TestType Unit -ShuffleSeed 852659930

Repeats the order of an earlier run, to reproduce a failure that it reported.

.INPUTS
None. This script does not accept pipeline input.

.OUTPUTS
None, or the Pester result object when PassThru is given.
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSAvoidUsingWriteHost', '',
    Justification = 'The summary is for a person at a console and for the log of a CI run, and its
    colors tell the passed, failed, and skipped tests apart. The CI system reads its commands from
    that log. No caller reads this output from the pipeline.')]
[CmdletBinding()]
param(
    [ValidateSet('Unit', 'Integration', 'Performance', 'Security', 'All')]
    [string]$TestType = 'All',

    [ValidateSet('Development', 'CI', 'Production')]
    [string]$Environment = 'Development',

    [string]$OutputPath,

    [switch]$CodeCoverage,

    [switch]$PassThru,

    [switch]$ShowReport,

    [string[]]$Tag = @(),

    [string[]]$ExcludeTag = @(),

    [switch]$Parallel,

    [int]$ThrottleLimit = 0,

    [switch]$NoShuffle,

    [int]$ShuffleSeed = 0
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
$testRoot = Join-Path -Path $repositoryRoot -ChildPath 'Tests'
if (-not $OutputPath) {
    $OutputPath = Join-Path -Path $testRoot -ChildPath 'Results'
}
$null = New-Item -Path $OutputPath -ItemType Directory -Force

. (Join-Path -Path $PSScriptRoot -ChildPath 'TestRunnerHelpers.ps1')

Write-Host "Test type: $TestType | Environment: $Environment" -ForegroundColor Green

$environmentCheck = Test-TestEnvironment -TestDataPath (Join-Path -Path $testRoot -ChildPath 'TestData')
if (-not $environmentCheck.Valid) {
    throw "The test environment is not ready. $($environmentCheck.Issues -join ' ')"
}
Import-Module -Name Pester -RequiredVersion 6.3.0

$configuration = Get-PesterConfiguration -Environment $Environment -ConfigPath $PSScriptRoot
$configuration.Run.RepoRoot = $repositoryRoot
$configuration.Run.PassThru = $true
$timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'

# The tests of the requested type
$typeFolders = @(
    Get-ChildItem -LiteralPath $testRoot -Directory |
        Where-Object { $_.Name -in 'Unit', 'Integration', 'Performance', 'Security' } |
        ForEach-Object { $_.FullName }
)
if ($typeFolders.Count -eq 0) {
    # A flat Tests folder (MOD-01): every test file is in the run, and the tag selects the type.
    $configuration.Run.Path = $testRoot
} elseif ($TestType -eq 'All') {
    # The Performance and Security folders exist only where such tests do (TST-43).
    $configuration.Run.Path = $typeFolders
} else {
    $configuration.Run.Path = Join-Path -Path $testRoot -ChildPath $TestType
}
if ($TestType -ne 'All') {
    $configuration.Filter.Tag = $TestType
}
if ($Tag.Count -gt 0) {
    # Several tags select a test that has any one of them, so these tags replace the tag of the
    # test type. The folder of the type still limits the run.
    $configuration.Filter.Tag = $Tag
}
if ($ExcludeTag.Count -gt 0) {
    $configuration.Filter.ExcludeTag = $ExcludeTag
}

# Code coverage
$configuration.CodeCoverage.Enabled = [bool]$CodeCoverage
if ($CodeCoverage) {
    $coverageFile = "Coverage-$TestType-$timestamp.xml"
    $configuration.CodeCoverage.OutputPath = Join-Path -Path $OutputPath -ChildPath $coverageFile
    Write-Host 'Code coverage enabled (profiler-based)' -ForegroundColor Green
}

# Parallel execution
if ($Parallel) {
    if ($TestType -in 'Performance', 'Integration') {
        Write-Warning "$TestType tests should not run in parallel; ignoring -Parallel."
    } else {
        $configuration.Run.Parallel = $true
        $configuration.Run.ParallelThrottleLimit = $ThrottleLimit
        $limitText = if ($ThrottleLimit -eq 0) { 'all processors' } else { "$ThrottleLimit files" }
        Write-Host "Parallel execution enabled (throttle: $limitText)" -ForegroundColor Green

        if ($CodeCoverage) {
            # A parallel run collects coverage, but with breakpoints instead of the profiler.
            Write-Warning 'Coverage in a parallel run uses breakpoints, not the profiler.'
        }
    }
}

# Shuffled order, in every run except a run of performance tests (TST-46). The settings file may
# have set the option either way, so it is set here in both cases.
$isShuffled = -not $NoShuffle -and $TestType -ne 'Performance'
$configuration.Run.Shuffle = $isShuffled
if ($isShuffled) {
    if ($ShuffleSeed -ne 0) {
        $configuration.Run.ShuffleSeed = $ShuffleSeed
        Write-Host "Shuffled execution replaying seed $ShuffleSeed" -ForegroundColor Green
    } else {
        Write-Host 'Shuffled execution enabled (the seed is printed below)' -ForegroundColor Green
    }
} else {
    Write-Host 'Shuffled execution is off (declared order)' -ForegroundColor Yellow
    if ($ShuffleSeed -ne 0) {
        Write-Warning 'This run is not shuffled; ignoring -ShuffleSeed.'
    }
}

# Test result report, with the type and the time in its name
$resultFile = "TestResults-$TestType-$timestamp.xml"
$configuration.TestResult.Enabled = $true
$configuration.TestResult.OutputPath = Join-Path -Path $OutputPath -ChildPath $resultFile

# Verbosity for the environment
if ($Environment -eq 'CI') {
    $configuration.Output.Verbosity = 'Normal'
} else {
    $configuration.Output.Verbosity = 'Detailed'
}

# The relative paths of the configuration files are resolved from the repository root.
Push-Location -LiteralPath $repositoryRoot
try {
    $configurationCheck = Test-PesterConfiguration -Configuration $configuration
    if (-not $configurationCheck.Valid) {
        throw "The Pester configuration is not valid. $($configurationCheck.Issues -join ' ')"
    }

    $startTime = Get-Date
    Write-Host "Test execution started at $($startTime.ToString('yyyy-MM-dd HH:mm:ss'))"
    $result = Invoke-Pester -Configuration $configuration
    $duration = (Get-Date) - $startTime
} finally {
    Pop-Location
}

if ($null -eq $result -or $result.PassedCount + $result.FailedCount -eq 0) {
    throw 'Pester ran no tests.'
}

# Summary
$failedColor = if ($result.FailedCount -gt 0) { 'Red' } else { 'Green' }
Write-Host ''
Write-Host 'Test Execution Summary:' -ForegroundColor Green
Write-Host "  Environment:  $Environment"
Write-Host "  Test type:    $TestType"
Write-Host "  Duration:     $($duration.ToString('hh\:mm\:ss'))"
Write-Host "  Total tests:  $($result.TotalCount)"
Write-Host "  Passed:       $($result.PassedCount)" -ForegroundColor Green
Write-Host "  Failed:       $($result.FailedCount)" -ForegroundColor $failedColor
Write-Host "  Skipped:      $($result.SkippedCount)" -ForegroundColor Yellow
Write-Host "  Inconclusive: $($result.InconclusiveCount)" -ForegroundColor Yellow
Write-Host "  Not run:      $($result.NotRunCount)"

# Coverage summary. The names are CoveragePercent, CommandsExecutedCount, and
# CommandsAnalyzedCount. The Pester 4 names CoveredPercent and NumberOfCommandsExecuted do not
# exist.
$coveragePercent = $null
if ($CodeCoverage -and $null -ne $result.CodeCoverage) {
    $coveragePercent = [math]::Round($result.CodeCoverage.CoveragePercent, 2)
    $coverageTarget = $result.CodeCoverage.CoveragePercentTarget
    $coverageColor = if ($coveragePercent -ge $coverageTarget) {
        'Green'
    } elseif ($coveragePercent -ge ($coverageTarget * 0.75)) {
        'Yellow'
    } else {
        'Red'
    }
    Write-Host "  Code Coverage: $coveragePercent% (target $coverageTarget%)" -ForegroundColor $coverageColor
    Write-Host "    Commands covered: $($result.CodeCoverage.CommandsExecutedCount)"
    Write-Host "    Commands total:   $($result.CodeCoverage.CommandsAnalyzedCount)"
    Write-Host "    Files analyzed:   $($result.CodeCoverage.FilesAnalyzedCount)"
}

# Performance summary. The Duration of a test is a TimeSpan: use TotalMilliseconds, not the
# object itself.
if ($TestType -in 'Performance', 'All') {
    $performanceRoot = Join-Path -Path $testRoot -ChildPath 'Performance'
    $performanceTests = @(
        $result.Tests | Where-Object {
            $_.ScriptBlock.File.StartsWith($performanceRoot, [System.StringComparison]::OrdinalIgnoreCase)
        }
    )
    if ($performanceTests.Count -gt 0) {
        $averageMs = ($performanceTests.Duration.TotalMilliseconds | Measure-Object -Average).Average
        Write-Host ''
        Write-Host 'Performance Summary:' -ForegroundColor Cyan
        Write-Host "  Average test duration: $([math]::Round($averageMs, 2))ms"

        $slowTests = $performanceTests |
            Where-Object { $_.Duration.TotalSeconds -gt 5 } |
            Sort-Object -Property Duration -Descending
        foreach ($slowTest in $slowTests) {
            $seconds = [math]::Round($slowTest.Duration.TotalSeconds, 2)
            Write-Host "  Slow test (over 5 s): $($slowTest.ExpandedPath): ${seconds}s" -ForegroundColor Yellow
        }
    }
}

# Failed tests, each with its error and a hint
if ($result.FailedCount -gt 0) {
    Write-Host ''
    Write-Host 'Failed tests:' -ForegroundColor Red
    foreach ($test in $result.Failed) {
        Write-Host "  - $($test.ExpandedPath)" -ForegroundColor Red
        if ($test.ErrorRecord.Count -eq 0) {
            # The setup of the block or of the file failed, and the error is on that block or file.
            Write-Host '    Did not run: the setup of its block or of its file failed.' -ForegroundColor Red
            continue
        }

        $testError = $test.ErrorRecord[0]
        Write-Host "    Error: $($testError.Exception.Message)" -ForegroundColor Red

        $hint = Get-TroubleshootingHint -ErrorRecord $testError
        if ($hint) {
            Write-Host "    Hint: $hint" -ForegroundColor Cyan
        }
    }
}

# Blocks whose setup or teardown failed. After a failed setup, the tests of the block did not run
# and have no error of their own.
if ($result.FailedBlocksCount -gt 0) {
    Write-Host ''
    Write-Host 'Failed blocks (setup or teardown errors):' -ForegroundColor Red
    foreach ($block in $result.FailedBlocks) {
        Write-Host "  - $($block.ExpandedPath)" -ForegroundColor Red
        foreach ($blockError in $block.ErrorRecord) {
            Write-Host "    $($blockError.Exception.Message)" -ForegroundColor Red

            $hint = Get-TroubleshootingHint -ErrorRecord $blockError
            if ($hint) {
                Write-Host "    Hint: $hint" -ForegroundColor Cyan
            }
        }
    }
}

# Files that failed discovery, setup, or teardown. A file that failed discovery adds nothing to
# FailedCount, so a suite can report 0 failed tests while whole files never ran.
if ($result.FailedContainersCount -gt 0) {
    Write-Host ''
    Write-Host 'Failed files (discovery, setup, or teardown errors):' -ForegroundColor Red
    foreach ($container in $result.FailedContainers) {
        Write-Host "  - $($container.Item)" -ForegroundColor Red
        foreach ($containerError in $container.ErrorRecord) {
            Write-Host "    $($containerError.Exception.Message)" -ForegroundColor Red

            $hint = Get-TroubleshootingHint -ErrorRecord $containerError
            if ($hint) {
                Write-Host "    Hint: $hint" -ForegroundColor Cyan
            }
        }
    }
}

# HTML report
if ($ShowReport) {
    $reportPath = Join-Path -Path $OutputPath -ChildPath "TestReport-$TestType-$timestamp.html"
    New-TestReport -TestResult $result -OutputPath $reportPath -CodeCoverage:$CodeCoverage
    Write-Host "Test report written: $reportPath" -ForegroundColor Green
}

# Metrics for trending. The seed is recorded because a shuffled failure can be repeated only
# while the seed outlives the console log.
$metrics = [ordered]@{
    TestType = $TestType
    Environment = $Environment
    Timestamp = Get-Date -Format 'o'
    Duration = $duration.TotalSeconds
    TotalTests = $result.TotalCount
    PassedTests = $result.PassedCount
    FailedTests = $result.FailedCount
    SkippedTests = $result.SkippedCount
    CodeCoverage = $coveragePercent
    Parallel = [bool]$configuration.Run.Parallel.Value
    Shuffle = [bool]$configuration.Run.Shuffle.Value
    ShuffleSeed = $result.Configuration.Run.ShuffleSeed.Value
    PesterVersion = (Get-Module -Name Pester).Version.ToString()
    PowerShellVersion = $PSVersionTable.PSVersion.ToString()
    Platform = [System.Environment]::OSVersion.Platform.ToString()
}
$metricsPath = Join-Path -Path $OutputPath -ChildPath "TestMetrics-$TestType-$timestamp.json"
$metrics | ConvertTo-Json | Set-Content -LiteralPath $metricsPath -Encoding utf8

if ($Environment -eq 'CI') {
    # GitHub Actions step outputs. The ::set-output command is deprecated and the runner warns: write
    # to the file that GITHUB_OUTPUT names.
    if ($env:GITHUB_OUTPUT) {
        $outputLines = @(
            "total-tests=$($result.TotalCount)"
            "passed-tests=$($result.PassedCount)"
            "failed-tests=$($result.FailedCount)"
            if ($null -ne $coveragePercent) {
                "code-coverage=$coveragePercent"
            }
        )
        Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value $outputLines -Encoding utf8
    }

    # GitHub Actions job summary
    if ($env:GITHUB_STEP_SUMMARY) {
        $summaryLines = @(
            "## Test Results - $TestType"
            ''
            '| Metric | Value |'
            '| --- | --- |'
            "| Total | $($result.TotalCount) |"
            "| Passed | $($result.PassedCount) |"
            "| Failed | $($result.FailedCount) |"
            "| Skipped | $($result.SkippedCount) |"
            if ($null -ne $coveragePercent) {
                "| Code coverage | $coveragePercent% (target $coverageTarget%) |"
            }
            ''
        )
        Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Value $summaryLines -Encoding utf8
    }

    # Azure Pipelines variables
    if ($env:BUILD_BUILDID) {
        Write-Host "##vso[task.setvariable variable=TotalTests]$($result.TotalCount)"
        Write-Host "##vso[task.setvariable variable=PassedTests]$($result.PassedCount)"
        Write-Host "##vso[task.setvariable variable=FailedTests]$($result.FailedCount)"
        if ($null -ne $coveragePercent) {
            Write-Host "##vso[task.setvariable variable=CodeCoverage]$coveragePercent"
        }
    }
}

if ($PassThru) {
    $result
    return
}

# The gate. Result also covers a failed BeforeAll or AfterAll and a file that failed discovery.
if ($result.Result -ne 'Passed') {
    $counts = $result.FailedCount, $result.FailedBlocksCount, $result.FailedContainersCount
    $summary = 'Failed tests: {0}. Failed blocks: {1}. Failed files: {2}.' -f $counts
    if ($configuration.Run.Shuffle.Value) {
        $seed = $result.Configuration.Run.ShuffleSeed.Value
        $summary = "$summary Replay with Run.ShuffleSeed = $seed."
    }
    throw "Pester result is '$($result.Result)'. $summary"
}

# CoveragePercentTarget sets the reported target and does not fail the run, so the script
# compares the figure and lists the uncovered commands for each file.
if ($null -ne $coveragePercent -and $coveragePercent -lt $coverageTarget) {
    Write-Host 'Uncovered commands:'
    foreach ($file in $result.CodeCoverage.CommandsMissed | Group-Object -Property File) {
        Write-Host "  $($file.Name): $($file.Count) command(s)"
        if ($env:GITHUB_ACTIONS) {
            Write-Host "::warning file=$($file.Name)::$($file.Count) uncovered command(s)"
        }
    }
    throw "Code coverage is $coveragePercent percent. The target is $coverageTarget."
}

Write-Host 'All tests passed.' -ForegroundColor Green
```

Notes on the script:

- To fail, it throws (CIC-05). The gate checks `Result`, not `FailedCount` alone (TST-42).
- `-Tag` replaces the tag of the test type. Several tags select a test that has any one of them, so
  an added tag would select more tests. The folder of the type still limits the run. Thus
  `-TestType Unit -Tag CrossPlatform` runs the tests under `Tests/Unit` that have the tag
  `CrossPlatform`. To make a selection smaller, use `-ExcludeTag`.
- A flat `Tests` folder (MOD-01) has no folder for a test type. The script then runs every test file
  in `Tests`, and only the tag of the test type selects the tests. There, `-Tag` thus decides the
  selection by itself.
- Every report in `Tests/Results` has the test type and the time in its name. A run thus does not
  overwrite the reports of another run, and one artifact pattern collects each kind of report:
  `Tests/Results/TestResults*.xml`, `Tests/Results/Coverage*.xml`, and
  `Tests/Results/TestMetrics*.json`. Do not commit the folder.
- `Run.Parallel` and `Run.Shuffle` are experimental. The script enables `Run.Parallel` only when the
  caller passes `-Parallel`. It shuffles every run except a run of performance tests (TST-46).
  `-NoShuffle` runs the tests in their declared order, for example to compare the result with a
  shuffled failure.
- The script targets PowerShell 7.6. For a project that declares Windows PowerShell 5.1 support,
  change the first line to `#requires -Version 5.1`. In a measurement with that line, the script and
  its helper functions ran under Windows PowerShell 5.1, with and without `-Parallel`.

### Quick Commands

```powershell
# Unit tests during development
./Tests/Invoke-Tests.ps1 -TestType Unit -Environment Development

# Unit tests with coverage and an HTML report
./Tests/Invoke-Tests.ps1 -TestType Unit -CodeCoverage -ShowReport

# Tests with a tag, leaving out the slow ones
./Tests/Invoke-Tests.ps1 -Tag 'Critical' -ExcludeTag 'Slow'

# Fast feedback: unit tests in parallel, without coverage
./Tests/Invoke-Tests.ps1 -TestType Unit -Parallel

# Repeat the order of a run that failed, then compare with the declared order
./Tests/Invoke-Tests.ps1 -TestType Unit -ShuffleSeed 852659930
./Tests/Invoke-Tests.ps1 -TestType Unit -NoShuffle

# What CI runs
./Tests/Invoke-Tests.ps1 -TestType All -Environment CI -CodeCoverage
./Tests/Invoke-Tests.ps1 -TestType Performance -Environment CI
./Tests/Invoke-Tests.ps1 -TestType Security -Environment CI
```

### Checking the Environment First

Before the runner loads Pester, it checks the environment: the PowerShell version, the required
version of Pester, and the test data folder. `Test-PesterConfiguration` checks the configuration.
See
[Pester Configuration Guide](./pester-configuration.md#validating-a-configuration-before-the-run).

```powershell
# Tests/TestRunnerHelpers.ps1
function Test-TestEnvironment {
    [CmdletBinding()]
    [OutputType('TestRunner.Check')]
    param(
        [string]$TestDataPath
    )

    $psVersion = $PSVersionTable.PSVersion
    # Each module is read in the pipeline. Member access on the whole result is an error under strict
    # mode when no Pester is installed, and the check could not report that.
    $pesterVersions = @(Get-Module -Name Pester -ListAvailable | ForEach-Object { $_.Version })

    $issues = @(
        # Pester 6 runs on Windows PowerShell 5.1 and on PowerShell 7.4 or later.
        if ($psVersion.Major -eq 5 -and $psVersion.Minor -lt 1) {
            "Windows PowerShell 5.1 is required (found $psVersion)."
        } elseif ($psVersion.Major -eq 6 -or ($psVersion.Major -eq 7 -and $psVersion.Minor -lt 4)) {
            "PowerShell 7.4 or later is required (found $psVersion)."
        }

        if ($pesterVersions.Count -eq 0) {
            'Required module missing: Pester.'
        } elseif ($pesterVersions -notcontains [version]'6.3.0') {
            "Pester 6.3.0 is required (found $($pesterVersions -join ', '))."
        }

        if ($TestDataPath -and -not (Test-Path -LiteralPath $TestDataPath)) {
            "Test data folder missing: $TestDataPath"
        }
    )

    [PSCustomObject]@{
        PSTypeName = 'TestRunner.Check'
        Valid = $issues.Count -eq 0
        Issues = $issues
    }
}
```

### Failure Hints

For each failed test, the runner prints the error. When it knows the message, it also prints a hint.
It does the same for each block whose setup or teardown failed, and for each file that failed
discovery, setup, or teardown. A test whose block or file failed setup did not run and has no error
of its own, and the runner says so. Add the messages that occur often in the project.

```powershell
# Tests/TestRunnerHelpers.ps1
function Get-TroubleshootingHint {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        # Not named $Error: that name belongs to an automatic variable (STY-13).
        [Parameter(Mandatory)]
        [System.Management.Automation.ErrorRecord]$ErrorRecord
    )

    $hints = [ordered]@{
        'Connection' = 'Check network connectivity and firewall settings.'
        'Authentication' = 'Verify credentials and permissions.'
        'Permission' = 'Run as administrator or check file permissions.'
        'Memory' = 'Increase available memory or optimize the code.'
        'Timeout' = 'Increase timeout values or optimize performance.'
        'Assert-Mock' = 'Assert-MockCalled was removed in Pester 6. Use Should -Invoke or Should-Invoke.'
        'not recognized' = 'Command not found. In Pester 6 each test file imports its own modules.'
        'for -ForEach' = 'An empty -ForEach fails discovery in Pester 6. Build test data in BeforeDiscovery.'
        'to measure or a' = 'Pipe the script block, not its result, to Should-BeFasterThan.'
    }

    # Only the message decides the hint. The name of a test or the path of a file says what is
    # tested, not what failed. The function returns the first hint that matches. The message for
    # Assert-MockCalled can also say "not recognized", so its hint comes before the hint for a
    # command that was not found.
    $message = $ErrorRecord.Exception.Message
    foreach ($keyword in $hints.Keys) {
        if ($message -match [regex]::Escape($keyword)) {
            return $hints[$keyword]
        }
    }
}
```

[Messages and Their Causes](#messages-and-their-causes) explains the Pester messages for the last
four hints.

### HTML Report

`-ShowReport` writes an HTML report of the run. Test names and error messages often contain `<`,
`>`, and `&`. These characters corrupt the report unless the function encodes them.

```powershell
# Tests/TestRunnerHelpers.ps1
function New-TestReport {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [object]$TestResult,

        [Parameter(Mandatory)]
        [string]$OutputPath,

        [switch]$CodeCoverage
    )

    $rows = foreach ($test in $TestResult.Tests) {
        $rowClass = switch ($test.Result) {
            'Passed' { 'test-passed' }
            'Failed' { 'test-failed' }
            default { '' }
        }
        $name = [System.Net.WebUtility]::HtmlEncode($test.ExpandedPath)
        $message = ''
        if ($test.ErrorRecord.Count -gt 0) {
            $message = [System.Net.WebUtility]::HtmlEncode($test.ErrorRecord[0].Exception.Message)
        }
        $milliseconds = [math]::Round($test.Duration.TotalMilliseconds, 2)

        $rowFormat = '        <tr class="{0}"><td>{1}</td><td>{2}</td><td>{3}ms</td><td>{4}</td></tr>'
        $rowFormat -f $rowClass, $name, $test.Result, $milliseconds, $message
    }

    $coverageRow = ''
    if ($CodeCoverage -and $null -ne $TestResult.CodeCoverage) {
        $percent = [math]::Round($TestResult.CodeCoverage.CoveragePercent, 2)
        $coverageRow = "<p><strong>Code Coverage:</strong> $percent%</p>"
    }

    $html = @"
<!DOCTYPE html>
<html>
<head>
    <meta charset="utf-8">
    <title>PowerShell Test Report</title>
    <style>
        body { font-family: Arial, sans-serif; margin: 20px; }
        .summary { background: #f0f0f0; padding: 15px; border-radius: 5px; margin-bottom: 20px; }
        table { border-collapse: collapse; width: 100%; }
        th, td { border: 1px solid #ddd; padding: 8px; text-align: left; }
        th { background-color: #f2f2f2; }
        .test-failed { background-color: #ffebee; }
        .test-passed { background-color: #e8f5e8; }
    </style>
</head>
<body>
    <h1>PowerShell Test Report</h1>
    <div class="summary">
        <h2>Summary</h2>
        <p><strong>Total Tests:</strong> $($TestResult.TotalCount)</p>
        <p><strong>Passed:</strong> $($TestResult.PassedCount)</p>
        <p><strong>Failed:</strong> $($TestResult.FailedCount)</p>
        <p><strong>Skipped:</strong> $($TestResult.SkippedCount)</p>
        <p><strong>Duration:</strong> $($TestResult.Duration)</p>
        $coverageRow
    </div>
    <h2>Test Results</h2>
    <table>
        <tr><th>Test Name</th><th>Result</th><th>Duration</th><th>Error Message</th></tr>
$($rows -join [Environment]::NewLine)
    </table>
</body>
</html>
"@

    if ($PSCmdlet.ShouldProcess($OutputPath, 'Write the HTML test report')) {
        try {
            Set-Content -LiteralPath $OutputPath -Value $html -Encoding utf8 -ErrorAction Stop
        } catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }
}
```

The function encodes with `[System.Net.WebUtility]::HtmlEncode`. You do not have to load an assembly
for that method. `[System.Web.HttpUtility]::HtmlEncode` gives the same text. But in a measurement on
Windows PowerShell 5.1, it failed with `Unable to find type [System.Web.HttpUtility]` until
`Add-Type -AssemblyName System.Web` ran. On PowerShell 7.6, it worked without that line.

### Metrics for Trending

Each run writes its counts, the seed, and the versions to `TestMetrics-<type>-<time>.json`. Keep the
files as build artifacts. To see a trend, read them back:

```powershell
# Tests/TestRunnerHelpers.ps1
function Get-TestTrend {
    [CmdletBinding()]
    [OutputType('TestRunner.Metrics')]
    param(
        [Parameter(Mandatory)]
        [string]$ResultsPath
    )

    try {
        $files = Get-ChildItem -LiteralPath $ResultsPath -Filter 'TestMetrics-*.json' -File -ErrorAction Stop
        $entries = foreach ($file in $files) {
            Get-Content -LiteralPath $file.FullName -Raw -ErrorAction Stop |
                ConvertFrom-Json -ErrorAction Stop
        }
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }

    foreach ($entry in $entries | Sort-Object -Property Timestamp) {
        $entry.PSObject.TypeNames.Insert(0, 'TestRunner.Metrics')
        $entry
    }
}
```

### Outputs for the CI System

With `-Environment CI` the runner publishes the counts to the CI system that it finds:

| CI system | How the runner knows | What it writes |
| --- | --- | --- |
| GitHub Actions | `GITHUB_OUTPUT` is set | Step outputs `total-tests`, `passed-tests`, `failed-tests`, and `code-coverage`, appended to the file that the variable names |
| GitHub Actions | `GITHUB_STEP_SUMMARY` is set | A Markdown table of the counts, shown as the job summary |
| Azure Pipelines | `BUILD_BUILDID` is set | The variables `TotalTests`, `PassedTests`, `FailedTests`, and `CodeCoverage`, with `##vso[task.setvariable]` |

Do not use the `::set-output` workflow command for step outputs. GitHub deprecated it in 2022, and
the file that `GITHUB_OUTPUT` names replaces it. The three behaviors in the table belong to the CI
services and were not measured there. The code that writes the two files ran locally, and the
variables contained the paths of temporary files.

### Cleaning Up After a Run

Tests write their files to `$TestDrive`, which Pester removes (TST-03). Such tests need no cleanup.
A suite can still leave files behind, in the temporary folder or as a temporary database. For such a
suite, run a cleanup function after the tests:

```powershell
# Tests/TestRunnerHelpers.ps1
function Clear-TestArtifact {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [string]$TempPath = [System.IO.Path]::GetTempPath(),

        [string]$DatabasePath
    )

    $leftovers = @(
        Get-ChildItem -LiteralPath $TempPath -Filter 'PesterTest*' -Force
        if ($DatabasePath -and (Test-Path -LiteralPath $DatabasePath)) {
            Get-Item -LiteralPath $DatabasePath
        }
    )

    foreach ($leftover in $leftovers) {
        if ($PSCmdlet.ShouldProcess($leftover.FullName, 'Remove the test artifact')) {
            try {
                Remove-Item -LiteralPath $leftover.FullName -Recurse -Force -ErrorAction Stop
            } catch {
                $PSCmdlet.WriteError($_)
            }
        }
    }
}
```

```powershell
$databasePath = Join-Path -Path $testRoot -ChildPath 'TestData/temp.db'
Clear-TestArtifact -DatabasePath $databasePath -Confirm:$false
```

## Result Object Reference

`Invoke-Pester` returns the result object when `Run.PassThru` is set, or with `-PassThru`.

| Use | Property |
| --- | --- |
| Outcome of the run | `Result`: the string `Passed` or `Failed` |
| Counts | `TotalCount`, `PassedCount`, `FailedCount`, `SkippedCount`, `InconclusiveCount`, `NotRunCount` |
| Failures outside tests | `FailedBlocksCount`, `FailedContainersCount` |
| Tests | `Tests`, `Passed`, `Failed`, `Skipped`, `Inconclusive`, `NotRun` |
| Failed setup or teardown blocks | `FailedBlocks` |
| Test files | `Containers`. Each has `Item`, `Result`, `Passed`, `ErrorRecord`, and `BeforeContainerFile`. |
| Test files that failed | `FailedContainers` |
| Coverage percentage | `CodeCoverage.CoveragePercent` |
| Coverage counts | `CodeCoverage.CommandsAnalyzedCount`, `CommandsExecutedCount`, `CommandsMissedCount`, `FilesAnalyzedCount` |
| Commands that did not run | `CodeCoverage.CommandsMissed`. Each has `File`, `Line`, and `Command`. |
| Coverage target | `CodeCoverage.CoveragePercentTarget` |
| Time | `Duration` on the run, on each file, and on each test. It is a `TimeSpan`. |
| Settings the run used | `Configuration` |

When coverage was not measured, `CodeCoverage` is `$null`. The Pester 4 names `CoveredPercent`,
`NumberOfCommandsExecuted`, and `NumberOfCommandsAnalyzed` do not exist.

`Duration` is a `TimeSpan`. Compare `$test.Duration.TotalMilliseconds` with a number, not
`$test.Duration` itself. The console shows one duration for each test, where Pester 5 printed the
user time and the framework time separately. The result object also has `UserDuration` and
`FrameworkDuration`.

Pester does not copy a tag on a `Describe` or `Context` block to the `Tag` property of the tests
inside it. In a measurement on 6.3.0, a test in a block tagged `Performance` had an empty `Tag`, and
the tag was on `$test.Block.Tag`.

### What a Failure Looks Like

A failed run does not always have a failed test. The values in this table were measured on Pester
6.3.0:

| What happened | `Result` | `FailedCount` | `FailedBlocksCount` | `FailedContainersCount` |
| --- | --- | --- | --- | --- |
| Two tests fail | `Failed` | 2 | 0 | 0 |
| `BeforeAll` throws in a block with one test | `Failed` | 1 | 1 | 0 |
| `AfterAll` throws after the tests passed | `Failed` | 0 | 1 | 0 |
| A file throws during discovery | `Failed` | 0 | 0 | 1 |
| `-ForEach` receives an empty list | `Failed` | 0 | 0 | 1 |
| A file contains no tests | `Passed` | 0 | 0 | 0 |

When Pester finds no test file at all, `Invoke-Pester` prints an error, returns no result object,
and sets `$LASTEXITCODE` to `-1`. That error goes to the information stream and not to the error
stream. A caller that merges the error stream with `2>&1` or passes `-ErrorVariable` does not see it.

The gate thus checks these three conditions, and never `FailedCount` alone (TST-42):

- There is a result.
- A test ran.
- `Result` is `Passed`.

`TotalCount` does not show that a test ran. It also counts the tests that a filter omitted and the
tests that were skipped. The values in this table were measured on Pester 6.3.0 with PowerShell
7.6.11 and Windows PowerShell 5.1:

| Run | `Result` | `TotalCount` | `NotRunCount` | `SkippedCount` | `PassedCount` |
| --- | --- | --- | --- | --- | --- |
| Three tests, `Filter.Tag` set to a tag that none has | `Passed` | 3 | 3 | 0 | 0 |
| Two tests, `Filter.Tag` set to the tag of one, which has `-Skip` | `Passed` | 2 | 1 | 1 | 0 |
| One test, which calls `Set-ItResult -Skipped` | `Passed` | 1 | 0 | 1 | 0 |

In some jobs, every selected test skips itself, as integration tests do when their service does not
answer. Such a job is thus a run in which no test ran. When the project wants such a job to pass,
compare `TotalCount` with `NotRunCount`. That comparison fails only when no test was selected.

The gate counts the tests that passed or failed, and fails when there is none. It thus also fails
when Pester discovered nothing.

When the session has the error preference `Stop`, `Invoke-Pester` also returns nothing when a
coverage path names nothing. The error `Could not resolve coverage path` above the message of the
gate then has the cause. The session has `Stop` when the runner is started with `pwsh -File`, and in
a GitHub Actions step with `shell: pwsh`. The line of the runner that sets `Stop` is not enough.
Started from a prompt whose preference is `Continue`, the run reports 0 percent, and the coverage
check of the runner fails:

```powershell
if ($null -eq $result -or $result.PassedCount + $result.FailedCount -eq 0) {
    throw 'Pester ran no tests.'
}

if ($result.Result -ne 'Passed') {
    $counts = $result.FailedCount, $result.FailedBlocksCount, $result.FailedContainersCount
    $summary = 'Failed tests: {0}. Failed blocks: {1}. Failed files: {2}.' -f $counts
    throw "Pester result is '$($result.Result)'. $summary"
}
```

### Messages and Their Causes

| Message | Cause |
| --- | --- |
| `was given an empty array for -ForEach`, or `was given $null for -ForEach` | A `-ForEach` list is empty or `$null`, usually because the file built it in `BeforeAll`. Build the list in `BeforeDiscovery`. |
| `No mock for command '...' matched the call` | Every mock of the command has a `-ParameterFilter` and none matched. Add a mock without a filter. |
| `A parameter cannot be found that matches parameter name 'Focus'` | `-Focus` does not exist in Pester 6. |
| `Pester Should -Be syntax is disabled` | `Should.DisableV5` is set and the file uses the `Should -Be` style. |
| `Expected a [scriptblock] to measure or a [timespan] to compare` | `Should-BeFasterThan` or `Should-BeSlowerThan` received something else. Pipe the script block. |
| `No test files were found and no scriptblocks were provided` | `Run.Path` names a folder without test files, or `Run.ExcludePath` removed them all. |
| `The term 'Assert-MockCalled' is not recognized`, or another message that names `Assert-MockCalled` | `Assert-MockCalled` was removed in Pester 6. When an older Pester is installed, PowerShell finds the command there, and the message is different. Use `Should-Invoke`. |
| `CommandNotFoundException` for a helper function | Another test file dot-sourced the helper, or the top level of a setup file did. |

## What a Test Takes From Its Caller

In a sequential run, strict mode and the error preference of the script that calls `Invoke-Pester`
also apply in the test files. In a parallel run, they do not, because each worker starts with an
empty runspace. A test that passes in an interactive session can thus fail when the runner script
runs it, and the reverse.

These results were measured on Pester 6.3.0 with PowerShell 7.6.11, PowerShell 7.7.1, and Windows
PowerShell 5.1. They were the same on each version. The test files set neither value themselves:

| The caller has | In the tests of a sequential run | In the tests of a parallel run |
| --- | --- | --- |
| `Set-StrictMode -Version Latest` in the script | Strict mode is on | Strict mode is off |
| `$ErrorActionPreference = 'Stop'` in the script | A failed cmdlet in the test fails the test. A module function continues. | Neither ends the test |
| `$global:ErrorActionPreference = 'Stop'` | A failed cmdlet in the test and a non-terminating error of a module function each fail the test | Neither ends the test |

A script that is started with `pwsh -File`, and a GitHub Actions step with `shell: pwsh`, run in the
global scope. Their preference is thus the one of the last row.

A `BeforeAll` that sets one of the values takes precedence for the code of the test file. So does
`Set-StrictMode -Off`. It does not change the preference that a module function sees.

Write a test so that its result is the same in each case:

- When a test needs strict mode, set it in the `BeforeAll` of the file.
- Pass `-ErrorAction` to a command whose non-terminating error the test expects (TST-17, TST-19).

## Checking Structure Without Running Tests

`Run.SkipRun` discovers every file and runs nothing. Use it to find files that fail discovery. With
`Filter.Tag = 'None'`, it also finds tests without a tag. Both scripts are in
[Pester Test Structure Guide](./test-structure-guide.md#checking-the-structure).

Run the discovery-only check as the first CI step. It finds a discovery failure fast. In a full run,
the same failure is difficult to diagnose.

## Parallel Test Execution

`Run.Parallel` is experimental and off by default. Unless the user asks, enable it only in the
fast-feedback job in CI (TST-48).

With the option on, Pester runs test files at the same time, each file in its own runspace of the
same process. The option works on PowerShell 7 and on Windows PowerShell 5.1. In the samples,
`$testRoot` contains the full path of the test folder.

```powershell
$configuration = New-PesterConfiguration
$configuration.Run.Path = $testRoot
$configuration.Run.Parallel = $true
$configuration.Run.ParallelThrottleLimit = 4

Invoke-Pester -Configuration $configuration
```

`Run.ParallelThrottleLimit` is the number of files that run at once. The default `0` uses every
processor. `1` does not disable parallel mode. The files still run in worker runspaces, one after
another.

Each worker prints nothing while it runs. The calling session then replays the output of every file
in discovery order. Console output, the `TestResult` report, and IDE integration thus behave as they
do in a sequential run. Only the concurrency differs. IDE integration was not tested.

This was measured on 6.3.0 with three files:

- Apart from the durations, the console output of the two runs differed only in the banner, which
  reads `Running tests from 3 files in parallel.`
- The NUnit reports differed only in their times.
- A warning that a test writes is the exception. It appears once, when the worker writes it, and not
  at the place of its test in the replayed output.

In the result object, the files are in the same order as in a sequential run. The `Duration` of the
run is the elapsed time, not the sum of the files. `UserDuration`, `FrameworkDuration`, and
`DiscoveryDuration` of the run are zero. Each file still has its own values.

### When Pester Runs Sequentially Instead

| Condition | What Pester does |
| --- | --- |
| A script block container is used (`Run.ScriptBlock`, or `New-PesterContainer -ScriptBlock`) | Warns `Run.Parallel currently parallelizes only file-based runs` and runs sequentially. |
| `Run.SkipRemainingOnFailure = 'Run'` | Warns that skipping after the first failure cannot span the worker runspaces, and runs sequentially. |
| Every file has the `#pester:no-parallel` directive | Runs sequentially without a warning. |

A file passed with `New-PesterContainer -Path`, with or without `-Data`, runs in parallel.

### Which Files to Opt Out

When a file cannot share the computer with other tests, put the `#pester:no-parallel` directive at
the start of the file:

```powershell
#pester:no-parallel
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

Describe 'Service restart' -Tag 'Integration' {
}
```

Pester runs such files one after another in the calling session, after the parallel batch ended.
There, they share the session state of the caller and write their output as they run. In a
measurement on 6.3.0, such a file read a global variable and a function of the calling session. It
also read a value that an earlier file of the same kind left. A file in a worker saw none of them.

Use the directive for these tests:

- Tests that use a fixed port, a shared database, or another resource of which there is only one.
- Tests that change the state of the whole process, such as an environment variable or the current
  location.
- Tests that measure time.

### Coverage in a Parallel Run

Pester also collects coverage in a parallel run. Each worker measures its file, and Pester merges
the results into one report. In a measurement on 6.3.0, the percentage was equal to that of a
sequential run.

A parallel run always measures with breakpoints, even when `CodeCoverage.UseBreakpoints` is
`$false`. The reason is that the profiler-based tracer cannot run in several runspaces at once.
Breakpoints are usually described as the slower method. A parallel run with coverage is thus not
necessarily faster than a sequential one. Before you choose, measure both. One measurement of the
two methods is in [Pester Configuration Guide](./pester-configuration.md#profiler-and-breakpoints).

The recommendation is still to divide CI into two jobs:

- A fast parallel job without coverage, for feedback.
- A sequential job with the profiler, for the coverage gate.

This division is a choice for performance that you can measure, and not a strict requirement.
[CI/CD Integration Guide](./cicd-integration.md#parallel-runs-and-coverage-in-ci) shows the jobs.

### A Lost File Is an Error

When a worker ends and returns no result, the run fails. This was measured on 6.3.0 with four files.
The top-level code of one of them throws a `PipelineStoppedException`, which stops its worker.
Pester writes the error of the worker and collects the other workers. It then fails with this
message:

```text
Parallel run lost the results of 1 of 4 file(s), the worker(s) running them did not return a
result. See the errors above for why. Lost: C:\repo\Tests\Unit\Bad.Tests.ps1
```

`Invoke-Pester` returns no result object, which the gate treats as a failure. The outcome is the
same when the caller runs with `$ErrorActionPreference = 'Stop'`. Pester writes the error of the
worker as a non-terminating error, so the run does not end before the message names the lost file.

Before 6.2, such a file disappeared. This was measured on 6.1.0 with the same files:

- With the default error preference, the run returned `Passed` with three files and three tests.
  That is one file fewer than it was given, and nothing in the result showed it.
- With `$ErrorActionPreference = 'Stop'`, the run ended at the error of the worker,
  `The pipeline has been stopped`, and named no file.

### Before Enabling Parallel Runs

Each worker starts with an empty runspace. A test file that needs a module, a variable, or a helper
that another test file loaded fails in a parallel run. First check that each file passes when it
runs alone. When the user asks for a setup file, put shared helpers in it (TST-48). See
[Pester Test Structure Guide](./test-structure-guide.md#shared-setup-files).

## Shuffled Test Order

`Run.Shuffle` is experimental and off by default. Enable it in every run, on the computer of a
developer and in CI (TST-46). Put the seed in the failure message. Only performance tests keep their
declared order. The shuffled order makes it safe to import the module once for each run (TST-05).

With the option on, Pester changes the order of the test files, of the blocks in each file, and of
the tests in each block. A test stays inside its `Context`, and a `Context` stays inside its
`Describe`. A suite that depends on the declared order then fails. The failure shows that the suite
does not comply with TST-31.

```powershell
$configuration = New-PesterConfiguration
$configuration.Run.Path = $testRoot
$configuration.Run.PassThru = $true
$configuration.Run.Shuffle = $true

$result = Invoke-Pester -Configuration $configuration
```

The run prints the seed that it used, and the result object contains it:

```text
Shuffling execution order using seed 314796220. Set 'Run.ShuffleSeed = 314796220' to repeat this order.
```

```powershell
$seed = $result.Configuration.Run.ShuffleSeed.Value
```

`Run.ShuffleSeed` is `0` by default, which selects a new seed for each run. To repeat the order of
an earlier run exactly, set the option to the seed of that run:

```powershell
$configuration.Run.ShuffleSeed = 314796220
```

The option changes only the order. It does not change which tests run or how filters apply.

You can use the option together with `Run.Parallel`. This was measured on Pester 6.3.0 with seed 1.
Each file had the same order of blocks and tests in a sequential run, in a parallel run, and when it
ran alone. Each run repeated exactly. Only the order of the files differs between the two modes.

A seed that Pester 6.2.0 printed gives another order on 6.3.0. Such a seed thus does not replay a
failure from before the update.

Do not shuffle performance tests (TST-46). A performance baseline depends on a fixed order, so the
runner script does not enable the option for a run of performance tests. The runner does shuffle a
run with `-TestType All`, which also contains the performance tests. Each performance test file thus
also starts with `#pester:no-shuffle`, as the file in
[Performance Test Template](./performance-test-template.md#the-run-is-not-shuffled) does.

### When a Test Fails Only in a Shuffled Run

A failure that appears only in a shuffled run is a defect in the tests, not in Pester. Pester
discovers and runs each file on its own, so most of the remaining order dependence is inside a file.
These are two examples:

- A `Describe` block leaves a `$script:` variable that another block reads.
- A `BeforeAll` creates a fixture that a later `Context` changes.

State in module scope still reaches other files when the module is imported once for each run
(TST-05).

1. Record the seed from the output or from the result object. Without it, you cannot repeat the
   order.
2. Run again with `Run.ShuffleSeed` set to that value. Check that the failure repeats.
3. Find the state that the tests share. It is usually a `$script:` variable, a file outside
   `$TestDrive`, an environment variable, or a mock whose calls are counted across blocks.
4. Correct the test, not the order. Move the setup into the block that needs it, or restore the
   state in `AfterEach`.

When a file must keep the order of its blocks, put the `#pester:no-shuffle` directive at the start
of the file. The blocks and tests of the file then keep their order. This was measured on Pester
6.3.0 under eleven seeds, with the directive before or after the `#Requires` line. The blocks and
tests of the file ran as written every time. The position of the file among the other files still
changed.

```powershell
#pester:no-shuffle
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

Describe 'Database migration steps' -Tag 'Integration' {
}
```

The directive states that the file depends on its order. That is acceptable for these files:

- A file for an integration scenario that is written as a sequence of steps.
- A performance test file.

In a unit test file, it is a defect.
