# CI/CD Integration Guide

This guide shows how to run Pester in a CI pipeline so that each problem that the gate finds fails
the build. It supports the CI rules in
[powershell-cicd.instructions.md](../powershell-cicd.instructions.md) and rules TST-40 to TST-42 in
[powershell-pester.instructions.md](../powershell-pester.instructions.md).

The gate script and the runner script ran on Pester 6.3.0 under PowerShell 7.6 and Windows
PowerShell 5.1. The inline scripts of the GitHub Actions workflow ran locally. The definitions of
the CI pipelines are well-formed, but no CI pipeline ran on a CI service. The keywords of the
restored jobs were not checked again against the documentation of the services.

Do not use emoji in generated code, in documentation, or in test output. Use plain text and ASCII
characters only (STY-06, TST-07).

## What the Pipeline Must Do

- Install PSScriptAnalyzer and Pester at fixed versions (CIC-02).
- Run both on every pull request, and fail when either reports a problem (CIC-01).
- Fail in each of these cases (TST-40, TST-42):

  - No tests ran.
  - The Pester result is not `Passed`.
  - Coverage is below 80 percent.
- Run on PowerShell 7.6. Add a Windows PowerShell 5.1 job only when the project declares 5.1 support
  (CIC-03).
- Omit every PowerShell version that is past its end-of-support date (CIC-04). Support for
  PowerShell 7.4 and 7.5 ended on 10-Nov-2026. See
  [powershell-version.instructions.md](../powershell-version.instructions.md).

Three facts about Pester 6.3.0 decide what the gate checks:

1. A failed run does not always have a failed test. An `AfterAll` that fails leaves `FailedCount` at
   0 and sets `FailedBlocksCount`. A file that fails discovery sets only `FailedContainersCount`.
   The property that covers every case is `Result`. The table is in
   [Test Execution Guide](./test-execution.md#what-a-failure-looks-like).
2. A run can have no failure and still test nothing:

   - A run whose files contain no tests has the result `Passed`.
   - A run whose filter selects no test, or whose selected tests are all skipped, also has the
     result `Passed`.
   - A run that finds no test file returns nothing. So does a run with a coverage path that names
     nothing, when the session has the error preference `Stop`, as a step with `shell: pwsh` has.

   The gate thus checks for `$null` and for a run in which no test passed or failed. `TotalCount`
   does not show that, because it also counts the tests that did not run. The measurements are in
   [Test Execution Guide](./test-execution.md#what-a-failure-looks-like).
3. `CodeCoverage.CoveragePercentTarget` does not fail a run. The script compares the percentage.

## Job Design

Three more facts decide how to divide the jobs:

1. Coverage and parallel runs do not combine well. Pester 6.1 and later merge coverage across the
   workers of a parallel run, but they collect that coverage with breakpoints. For feedback, run a
   fast parallel job without coverage. For the gate, run a separate sequential job with the
   profiler.
2. A file that fails discovery adds nothing to `FailedCount`. Every gate checks `Result`, and a fast
   discovery-only job runs first.
3. Pester 6.0.0, 6.0.1, and 6.1.0 do not import on PowerShell 7.4.0 to 7.4.4. Their `net8.0`
   assembly refers to `System.Management.Automation` 7.4.5.0, which those releases do not have.
   `Import-Module` thus fails where the module registers its type converter. The error is
   `Cannot convert the "PesterConfigurationDeserializer" value of type "System.String" to type "System.Type"`.

   The three versions import on 7.4.5 and later. The assembly of Pester 6.2.0 refers to 7.4.0.0, and
   that version imports on every 7.4 release. This was measured on Linux, macOS, and Windows with
   PowerShell 7.4.0 to 7.4.7 and 7.4.22. The assembly of Pester 6.3.0 refers to 7.4.0.0 as well. In
   a measurement on PowerShell 7.4.0 on Windows, Pester 6.3.0 imported without an error and ran a
   test.

   Hosted runners have the latest patch release, so the failure affects self-hosted agents and
   container images that stay on PowerShell 7.4.0 to 7.4.4. A job that installs exactly Pester 6.3.0
   (CIC-02) does not have this failure.

```text
validate (discovery only, fast)
    |
    +--> test                     (operating system matrix, parallel, no coverage: fast feedback)
    +--> coverage                 (sequential, coverage gate)
    +--> test-windows-powershell  (Windows PowerShell 5.1, when the project declares it)
```

## The Gate Script

Keep the logic in one script, `Tests/Invoke-Tests.ps1`, that the CI pipeline and a developer both
call. The standard one is the runner in
[Test Execution Guide](./test-execution.md#the-test-runner-script). It takes the test type and the
environment, writes the reports, and applies the gate.

The CI pipelines in this guide call the runner. CI passes `-Environment CI`. In the job that has the
coverage gate, it also passes `-CodeCoverage`. Without that switch, the runner does not measure
coverage.

Keep the script and the settings files in the `Tests` folder.
[Pester Test Structure Guide](./test-structure-guide.md#test-directory-layout) shows the layout. A
`build` folder beside `Tests` is the alternative. Both are one level below the repository root, so
only the path in each call changes.

The alternative is the minimal script below, which has only the gate and its reports. With it, each
call in a CI pipeline becomes `./Tests/Invoke-Tests.ps1` without the test type and environment. The
reports are `out/testResults.xml` and `out/coverage.xml`. The name of the test folder is in one
place, the `TestRoot` parameter.

```powershell
#requires -Version 7.6

<#
.SYNOPSIS
Runs the Pester tests and fails when the quality gate is not met.

.DESCRIPTION
Runs every test under the test root with code coverage, and writes a test result report and a
coverage report. Throws when no tests ran, when the Pester result is not 'Passed', or when code
coverage is below 80 percent.

.PARAMETER TestRoot
Folder that contains the test files. The default is the Tests folder of the repository.

.PARAMETER OutputPath
Folder that receives testResults.xml and coverage.xml. The default is the out folder of the
repository.

.PARAMETER TestResultFormat
Format of the test result report.

.PARAMETER CoverageFormat
Format of the coverage report.

.EXAMPLE
./Tests/Invoke-Tests.ps1

Runs the tests of the repository and applies the gate.

.EXAMPLE
./Tests/Invoke-Tests.ps1 -TestResultFormat JUnitXml -CoverageFormat Cobertura

Writes the reports in the formats that GitLab CI reads.

.INPUTS
None. This script does not accept pipeline input.

.OUTPUTS
None. The script throws when the gate is not met.
#>
[CmdletBinding()]
param(
    [string]$TestRoot,

    [string]$OutputPath,

    [ValidateSet('NUnitXml', 'NUnit3', 'JUnitXml')]
    [string]$TestResultFormat = 'NUnitXml',

    [ValidateSet('JaCoCo', 'Cobertura')]
    [string]$CoverageFormat = 'JaCoCo'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
if (-not $TestRoot) {
    $TestRoot = Join-Path -Path $repositoryRoot -ChildPath 'Tests'
}
if (-not $OutputPath) {
    $OutputPath = Join-Path -Path $repositoryRoot -ChildPath 'out'
}
$null = New-Item -Path $OutputPath -ItemType Directory -Force

Import-Module -Name Pester -RequiredVersion 6.3.0

$configuration = New-PesterConfiguration
$configuration.Run.Path = $TestRoot
$configuration.Run.RepoRoot = $repositoryRoot
$configuration.Run.PassThru = $true
$configuration.Run.Shuffle = $true
$configuration.CodeCoverage.Enabled = $true
$configuration.CodeCoverage.Path = @(
    Join-Path -Path $repositoryRoot -ChildPath 'Public'
    Join-Path -Path $repositoryRoot -ChildPath 'Private'
)
$configuration.CodeCoverage.CoveragePercentTarget = 80
$configuration.CodeCoverage.OutputFormat = $CoverageFormat
$configuration.CodeCoverage.OutputPath = Join-Path -Path $OutputPath -ChildPath 'coverage.xml'
$configuration.TestResult.Enabled = $true
$configuration.TestResult.OutputFormat = $TestResultFormat
$configuration.TestResult.OutputPath = Join-Path -Path $OutputPath -ChildPath 'testResults.xml'

$result = Invoke-Pester -Configuration $configuration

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

Notes on the script:

- The script is the gate from the testing rules, with reports and parameters added. The three checks
  are the same, in the same order. The coverage check compares with the configured target, which the
  script sets to 80 (TST-40). When that check fails, it lists the uncovered commands for each file.
- Every path comes from `$PSScriptRoot`, so the script works from any current location.
- The script sets `Run.RepoRoot`, so Pester finds shared setup files even in a checkout that has no
  `.git` folder. See [Pester Configuration Guide](./pester-configuration.md#runreporoot).
- The script does not enable `Run.Throw` or `Run.Exit`. When a test fails, either option would end
  the script inside `Invoke-Pester`, before the script can report the counts. Neither option reports
  a run without tests.
- When no test file exists under the test root, `Invoke-Pester` writes an error and returns nothing.
  The error does not always stop the script, because the preference set in a script does not reach
  the functions of a module. The check for `$null` turns the missing result into a failure.
- When the session has the error preference `Stop`, `Invoke-Pester` also returns nothing when a
  coverage path names nothing. A step with `shell: pwsh` has it, and so has a script that sets it
  and is started with `pwsh -File`. The script then fails with `Pester ran no tests.`, which names
  the wrong cause. The error `Could not resolve coverage path` above that message has the cause.
- In a project that declares Windows PowerShell 5.1 support, change the first line to
  `#requires -Version 5.1`. The script uses no feature that a later version added.

To enforce tags in CI (TST-04), run a check for untagged tests before the run. The check is in
[Pester Test Structure Guide](./test-structure-guide.md#finding-untagged-tests).

## GitHub Actions

```yaml
name: PowerShell Testing

on:
  push:
    branches: [main, develop]
  pull_request:
    branches: [main]
  schedule:
    # Every night at 02:00 UTC
    - cron: '0 2 * * *'

permissions:
  contents: read

env:
  POWERSHELL_TELEMETRY_OPTOUT: 1
  PESTER_VERSION: '6.3.0'

jobs:
  # Fast structural check. It finds an empty -ForEach, a file that cannot be discovered on its
  # own, and a configuration value of the wrong type, without running a test.
  validate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Install Pester
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Install-PSResource -Name Pester -Version $env:PESTER_VERSION -TrustRepository

      - name: Discovery-only pass
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Import-Module -Name Pester -RequiredVersion $env:PESTER_VERSION

          $configuration = New-PesterConfiguration
          $configuration.Run.Path = Join-Path -Path $env:GITHUB_WORKSPACE -ChildPath 'Tests'
          $configuration.Run.RepoRoot = $env:GITHUB_WORKSPACE
          $configuration.Run.SkipRun = $true
          $configuration.Run.PassThru = $true
          $configuration.Output.CIFormat = 'GithubActions'

          $result = Invoke-Pester -Configuration $configuration

          if ($null -eq $result) {
              throw 'Pester found no test files.'
          }
          if ($result.Result -ne 'Passed') {
              foreach ($container in $result.FailedContainers) {
                  Write-Host "::error file=$($container.Item)::Discovery failed"
              }
              throw "$($result.FailedContainersCount) file(s) failed discovery."
          }
          Write-Host "Discovered $($result.TotalCount) tests in $(@($result.Containers).Count) files."

      - name: Verify every test is tagged
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Import-Module -Name Pester -RequiredVersion $env:PESTER_VERSION

          $configuration = New-PesterConfiguration
          $configuration.Run.Path = Join-Path -Path $env:GITHUB_WORKSPACE -ChildPath 'Tests'
          $configuration.Run.RepoRoot = $env:GITHUB_WORKSPACE
          $configuration.Run.SkipRun = $true
          $configuration.Run.PassThru = $true
          # The reserved value None selects the tests that have no tag.
          $configuration.Filter.Tag = 'None'
          $configuration.Output.Verbosity = 'None'

          $result = Invoke-Pester -Configuration $configuration

          # ShouldRun marks what the filter selected. TotalCount ignores the filter.
          $untagged = @($result.Tests | Where-Object -Property ShouldRun)
          foreach ($test in $untagged) {
              Write-Host "::error::Untagged test: $($test.ExpandedPath)"
          }
          if ($untagged.Count -gt 0) {
              throw "$($untagged.Count) test(s) have no tag."
          }

  test:
    needs: validate
    runs-on: ${{ matrix.os }}
    strategy:
      fail-fast: false
      matrix:
        # Hosted runners carry a supported PowerShell 7. Do not add a PowerShell version that is
        # past its end-of-support date (CIC-04).
        os: [windows-latest, ubuntu-latest, macos-latest]
    steps:
      - uses: actions/checkout@v7

      - name: Cache PowerShell modules
        uses: actions/cache@v6
        with:
          path: |
            ~/.local/share/powershell/Modules
            ~/Documents/PowerShell/Modules
            ~/Documents/WindowsPowerShell/Modules
          key: ${{ runner.os }}-pester-${{ env.PESTER_VERSION }}-${{ hashFiles('**/*.psd1') }}
          restore-keys: |
            ${{ runner.os }}-pester-${{ env.PESTER_VERSION }}-

      - name: Install build tools
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Install-PSResource -Name PSScriptAnalyzer -Version 1.25.0 -TrustRepository
          Install-PSResource -Name Pester -Version $env:PESTER_VERSION -TrustRepository

      - name: Run PSScriptAnalyzer
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          $findings = @(Invoke-ScriptAnalyzer -Path . -Recurse -Settings PSGallery)
          $findings | Format-Table -Property Severity, RuleName, ScriptName, Line -AutoSize
          if ($findings.Count -gt 0) {
              throw "PSScriptAnalyzer reported $($findings.Count) finding(s)."
          }

      # Fast feedback: the unit tests in parallel, without coverage.
      - name: Run unit tests
        shell: pwsh
        run: ./Tests/Invoke-Tests.ps1 -TestType Unit -Environment CI -Parallel

      # Integration tests share external resources, so they never run in parallel.
      - name: Run integration tests
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          $result = ./Tests/Invoke-Tests.ps1 -TestType Integration -Environment CI -PassThru
          if ($result.Result -ne 'Passed') {
              # A failed integration test is reported as a warning and does not fail the build.
              Write-Warning "Integration tests failed: $($result.FailedCount) failure(s)."
          }
          # Invoke-Pester left the number of failures in the exit code, which fails the step.
          $global:LASTEXITCODE = 0

      - name: Upload test results
        if: always()
        uses: actions/upload-artifact@v7
        with:
          name: test-results-${{ matrix.os }}
          path: Tests/Results/

  # Coverage runs sequentially, so it can use the profiler-based tracer. Like every run of the
  # runner it is shuffled: a new seed for each run, printed at the start and named when it fails.
  coverage:
    needs: validate
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v7

      - name: Install Pester
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Install-PSResource -Name Pester -Version $env:PESTER_VERSION -TrustRepository

      - name: Run tests with coverage
        shell: pwsh
        run: ./Tests/Invoke-Tests.ps1 -TestType Unit -Environment CI -CodeCoverage

      - name: Upload coverage
        if: always()
        uses: actions/upload-artifact@v7
        with:
          name: coverage
          path: Tests/Results/

      - name: Upload coverage to Codecov
        uses: codecov/codecov-action@v7
        with:
          files: Tests/Results/Coverage-*.xml
          flags: powershell
        env:
          CODECOV_TOKEN: ${{ secrets.CODECOV_TOKEN }}

  security-scan:
    needs: validate
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v7

      - name: Install Pester
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Install-PSResource -Name Pester -Version $env:PESTER_VERSION -TrustRepository

      # A security suite that discovers no tests must fail the build: the runner throws
      # 'Pester ran no tests.' Attack data built in BeforeAll instead of BeforeDiscovery empties
      # the suite without any other message.
      - name: Run security tests
        shell: pwsh
        run: ./Tests/Invoke-Tests.ps1 -TestType Security -Environment CI

      - name: Run credential scan
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          $credentialPatterns = @(
              '(?i)(password|pwd|pass)\s*[:=]\s*["''][^"''\s]{8,}'
              '(?i)(api[_-]?key|apikey)\s*[:=]\s*["'']?[a-zA-Z0-9]{20,}'
              '(?i)(secret|token)\s*[:=]\s*["'']?[a-zA-Z0-9]{16,}'
          )

          $files = Get-ChildItem -Path . -Recurse -File -Include '*.ps1', '*.psm1', '*.psd1'
          $leaks = @(
              foreach ($file in $files) {
                  Select-String -LiteralPath $file.FullName -Pattern $credentialPatterns
              }
          )

          # Only the place is printed. The matched text may be a secret (CIC-06).
          foreach ($leak in $leaks) {
              Write-Warning "Potential credential leak in $($leak.Path), line $($leak.LineNumber)"
          }
          if ($leaks.Count -gt 0) {
              throw "Credential leaks detected: $($leaks.Count) issue(s)."
          }

  performance-baseline:
    needs: validate
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v7

      - name: Install Pester
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Install-PSResource -Name Pester -Version $env:PESTER_VERSION -TrustRepository

      # Never in parallel and never with coverage: both distort the measurement.
      - name: Run performance tests
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          $result = ./Tests/Invoke-Tests.ps1 -TestType Performance -Environment CI -PassThru
          if ($result.Result -ne 'Passed') {
              # Performance tests give warnings, not failures.
              Write-Warning "Performance regression: $($result.FailedCount) test(s) exceeded the baseline."
          }
          $global:LASTEXITCODE = 0

      # The folder has the test results and the metrics file of the run, for trending.
      - name: Upload performance results
        if: always()
        uses: actions/upload-artifact@v7
        with:
          name: performance-results
          path: Tests/Results/
```

### GitHub Actions Notes

- `actions/setup-powershell` is not an official action. GitHub-hosted runners have a supported
  PowerShell 7 installed (`shell: pwsh`), and `windows-latest` also has Windows PowerShell 5.1
  (`shell: powershell`). To use one of these versions, select its shell. You do not have to install
  it.
- When a step needs a specific release, assert that release. Do not assume what the runner image
  has. The runner script and the gate script assert it with their `#requires -Version 7.6` line. An
  inline step does so with a check:

  ```powershell
  if ($PSVersionTable.PSVersion -lt [version]'7.6') {
      throw "PowerShell 7.6 or later is needed, and this is $($PSVersionTable.PSVersion)."
  }
  ```

- `::set-output` is deprecated, and the GitHub runner writes a warning when a step uses it. Write
  step outputs to the file that `GITHUB_OUTPUT` names, as the runner script does:
  `Add-Content -LiteralPath $env:GITHUB_OUTPUT -Value 'name=value'`. The script also writes a table
  of the counts, and the coverage figure, to `GITHUB_STEP_SUMMARY`.
- With `Output.CIFormat = 'GithubActions'`, Pester writes `::error` and `::warning` annotations,
  which show a failure inline on the diff of the pull request. `Auto` detects GitHub Actions, but an
  explicit value is clearer. `Tests/PesterConfiguration.CI.psd1` sets it. The alternative is to set
  nothing and to use `Auto`.
- With `fail-fast: false`, the failure of one platform does not cancel the others. The run thus
  shows every platform that failed.
- The cache key contains the Pester version and the hash of the `.psd1` files. A new Pester version
  or a changed manifest thus fills the cache again.
- The matrix covers Windows, Linux, and macOS (CIC-16). A project that supports one operating
  system keeps one job. See [Alternative: One Job](#alternative-one-job).
- The nightly schedule runs the same jobs without a commit (CIC-17). It finds a failure that comes
  from the runner image or from a dependency.
- The PSScriptAnalyzer step uses the `PSGallery` preset, which has the rules that the PowerShell
  Gallery applies. The alternatives are `-Severity ParseError, Error, Warning` and the settings file
  of the repository. See [powershell-cicd.instructions.md](../powershell-cicd.instructions.md). A
  severity list without `ParseError` passes a file that does not parse. That is true for a list
  after the parameter and for one under the `Severity` key of a settings file (CIC-01).
- The Codecov token comes from a repository secret (CIC-06). Codecov reads `JaCoCo` and
  `Cobertura` reports.
- The credential scan is part of the security gate (CIC-12). It prints the file and the line of a
  match, never the matched text.
- The integration and performance steps report a failure as a warning. See
  [Failing Correctly](#failing-correctly).
- The security and performance jobs (CIC-12, CIC-13) run the tests that TST-43 requires. These are
  security tests for credential handling and input validation, and performance tests for a function
  that processes more than 100 items. When the test folder of a job does not exist, remove the job.
  A run that finds no test file fails.
- `Run.Parallel` is experimental. The `-Parallel` switch of the unit test step is the default that
  the owner of the standards chose, for fast feedback. Without the switch, the step runs the same
  tests sequentially.
- The workflow references each action by a release tag (CIC-09). A full commit ID is the stricter
  choice. Look up the ID. Write the tag after it in a comment.

### Alternative: One Job

A project that supports one operating system and uses the minimal gate script needs one job that
runs on pull requests:

```yaml
name: Quality gates

on:
  pull_request:
    branches: [main]

permissions:
  contents: read

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      - name: Install build tools
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          Install-PSResource -Name PSScriptAnalyzer -Version 1.25.0 -TrustRepository
          Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository

      - name: Run PSScriptAnalyzer
        shell: pwsh
        run: |
          $ErrorActionPreference = 'Stop'
          $findings = @(Invoke-ScriptAnalyzer -Path . -Recurse -Severity ParseError, Error, Warning)
          $findings | Format-Table -Property Severity, RuleName, ScriptName, Line -AutoSize
          if ($findings.Count -gt 0) {
              throw "PSScriptAnalyzer reported $($findings.Count) finding(s)."
          }

      - name: Run Pester
        shell: pwsh
        run: ./Tests/Invoke-Tests.ps1

      - name: Upload reports
        if: always()
        uses: actions/upload-artifact@v7
        with:
          name: test-reports
          path: out/
```

When the code is Windows-only, use `runs-on: windows-latest`.

The gate script requires PowerShell 7.6 through its `#requires` line. On a runner image that has an
older version, the job thus fails with a clear message.

Pester detects GitHub Actions and writes each failed test as an `::error::` command, which GitHub
shows as an annotation on the run. You do not have to set an option for this.

### Windows PowerShell 5.1 Job

Add this job only when the project declares Windows PowerShell 5.1 support (CIC-03). Put the job
under `jobs:` beside the `test` job. From Pester 6.2, a parallel run works under Windows PowerShell
5.1 as well.

```yaml
  test-windows-powershell:
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v7

      - name: Install Pester
        shell: powershell
        run: |
          $ErrorActionPreference = 'Stop'
          Install-Module -Name Pester -RequiredVersion 6.3.0 -Scope CurrentUser -Force -SkipPublisherCheck

      - name: Run Pester
        shell: powershell
        run: ./Tests/Invoke-Tests.ps1
```

With the runner script, the last step calls it with `-TestType Unit -Environment CI`. With either
script, the first line of the script is then `#requires -Version 5.1`.

The job uses `Install-Module`, because PSResourceGet is not part of Windows PowerShell 5.1 (VER-08).
Windows PowerShell includes Pester 3.4.0, which has a different publisher, so the installation needs
`-SkipPublisherCheck`. A step that runs under both versions checks for the command first:

```powershell
# Install-PSResource is part of PowerShell 7.4 and later. Windows PowerShell 5.1 needs Install-Module.
if (Get-Command -Name Install-PSResource -ErrorAction Ignore) {
    Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository
} else {
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
    Install-Module -Name Pester -RequiredVersion 6.3.0 -Scope CurrentUser -Force -SkipPublisherCheck
}
```

## Azure Pipelines

```yaml
# azure-pipelines.yml
trigger:
  branches:
    include:
      - main
      - develop
  paths:
    exclude:
      - README.md
      - docs/*

pr:
  branches:
    include:
      - main
  paths:
    exclude:
      - README.md
      - docs/*

schedules:
  - cron: '0 2 * * *'
    displayName: Daily build
    branches:
      include:
        - main

variables:
  POWERSHELL_TELEMETRY_OPTOUT: 1

stages:
  - stage: Test
    displayName: Testing stage
    jobs:
      - job: TestWindows
        displayName: Test on Windows
        pool:
          vmImage: windows-latest
        strategy:
          matrix:
            PS7:
              powershellVersion: '7'
              usePwsh: true
            # Keep this leg only when the project declares Windows PowerShell 5.1 support (CIC-03).
            PS5:
              powershellVersion: '5.1'
              usePwsh: false
        steps:
          - task: PowerShell@2
            displayName: Install build tools
            inputs:
              targetType: inline
              pwsh: $(usePwsh)
              script: |
                $ErrorActionPreference = 'Stop'
                Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
                Install-Module -Name Pester -RequiredVersion 6.3.0 -Scope CurrentUser -Force -SkipPublisherCheck
                Install-Module -Name PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope CurrentUser -Force

          - task: PowerShell@2
            displayName: Run PSScriptAnalyzer
            inputs:
              targetType: inline
              pwsh: $(usePwsh)
              script: |
                $ErrorActionPreference = 'Stop'
                $findings = @(Invoke-ScriptAnalyzer -Path . -Recurse -Settings PSGallery)
                $findings | Format-Table -Property Severity, RuleName, ScriptName, Line -AutoSize
                if ($findings.Count -gt 0) {
                    Write-Host "##vso[task.logissue type=error]PSScriptAnalyzer found $($findings.Count) issue(s)"
                    throw "PSScriptAnalyzer reported $($findings.Count) finding(s)."
                }

          # The runner sets the variables TotalTests, PassedTests, FailedTests, and CodeCoverage
          # with ##vso[task.setvariable].
          - task: PowerShell@2
            displayName: Run tests
            inputs:
              targetType: filePath
              filePath: Tests/Invoke-Tests.ps1
              arguments: -TestType All -Environment CI -CodeCoverage
              pwsh: $(usePwsh)

          - task: PublishTestResults@2
            displayName: Publish test results
            condition: always()
            inputs:
              testResultsFormat: NUnit
              testResultsFiles: Tests/Results/TestResults*.xml
              testRunTitle: PowerShell Tests - $(Agent.OS) - PS$(powershellVersion)

          # PublishCodeCoverageResults@1 is deprecated. Version 2 takes summaryFileLocation
          # directly and infers the format.
          - task: PublishCodeCoverageResults@2
            displayName: Publish code coverage
            condition: always()
            inputs:
              summaryFileLocation: Tests/Results/Coverage*.xml

      - job: TestLinux
        displayName: Test on Linux
        pool:
          vmImage: ubuntu-latest
        steps:
          - task: PowerShell@2
            displayName: Install Pester
            inputs:
              targetType: inline
              pwsh: true
              script: |
                $ErrorActionPreference = 'Stop'
                Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository

          # Only the unit tests that are tagged CrossPlatform run on Linux.
          - task: PowerShell@2
            displayName: Run cross-platform tests
            inputs:
              targetType: filePath
              filePath: Tests/Invoke-Tests.ps1
              arguments: -TestType Unit -Tag CrossPlatform -Environment CI
              pwsh: true

  - stage: Security
    displayName: Security scanning
    dependsOn: Test
    condition: succeeded()
    jobs:
      - job: SecurityScan
        displayName: Security analysis
        pool:
          vmImage: windows-latest
        steps:
          - task: PowerShell@2
            displayName: Install Pester
            inputs:
              targetType: inline
              pwsh: true
              script: |
                $ErrorActionPreference = 'Stop'
                Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository

          - task: PowerShell@2
            displayName: Security tests
            inputs:
              targetType: filePath
              filePath: Tests/Invoke-Tests.ps1
              arguments: -TestType Security -Environment CI
              pwsh: true

  - stage: Deploy
    displayName: Deployment
    dependsOn:
      - Test
      - Security
    condition: and(succeeded(), eq(variables['Build.SourceBranch'], 'refs/heads/main'))
    jobs:
      - deployment: DeployProduction
        displayName: Deploy to PowerShell Gallery
        environment: Production
        strategy:
          runOnce:
            deploy:
              steps:
                - task: PowerShell@2
                  displayName: Publish to PowerShell Gallery
                  inputs:
                    targetType: inline
                    pwsh: true
                    script: |
                      # Publish logic here
                      Write-Host 'Publishing to PowerShell Gallery...'
```

Notes on the pipeline:

- The `PS5` leg of the matrix is for a project that declares Windows PowerShell 5.1 support
  (CIC-03). If the project does not declare it, remove the leg. `pwsh: true` runs a step in
  PowerShell 7. On a Windows agent, `pwsh: false` runs it in Windows PowerShell 5.1. With that leg,
  the first line of the runner is `#requires -Version 5.1`.
- The Windows job installs with `Set-PSRepository` and `Install-Module`, which work in both legs.
  A job that runs only PowerShell 7, such as the Linux job, uses `Install-PSResource` (VER-08).
- Because of the path filters, a change to only `README.md` or `docs/` does not start a build.
- `PublishTestResults@2` reads the NUnit report. Both publish tasks run with `condition: always()`,
  so that a failed run still shows its results.
- Pester detects Azure Pipelines and writes failures as logging commands. The CI configuration file
  can state the format with `Output.CIFormat = 'AzureDevops'`. You do not have to set an option.
- Give the tests that run on every platform the tag `CrossPlatform`. `-Tag` replaces the tag of the
  test type, so the Linux job runs the tests under `Tests/Unit` that have that tag.
- The deployment stage runs after the test and security stages, on the main branch. The rule for a
  module that is published is narrower: CIC-08 publishes only from a tagged release, with the API
  key from a secret. To follow that rule here, do these steps:

  1. Change the condition to
     `and(succeeded(), startsWith(variables['Build.SourceBranch'], 'refs/tags/v'))`.
  2. Add the tag to the trigger.

## Other CI Systems

The pattern is the same in every CI system. A step fails when the script throws. Do these steps:

1. Install the tools at fixed versions (CIC-02).
2. Call the script.
3. Publish the reports that the script wrote.

### Jenkins

Jenkins reads JUnit test results with the `junit` step. Thus set
`TestResult.OutputFormat = 'JUnitXml'` in `Tests/PesterConfiguration.CI.psd1`.

```groovy
pipeline {
    agent none

    environment {
        POWERSHELL_TELEMETRY_OPTOUT = '1'
    }

    stages {
        stage('Test') {
            parallel {
                // Keep this stage only when the project declares Windows PowerShell 5.1 support.
                stage('Windows PowerShell 5.1') {
                    agent { label 'windows' }
                    steps {
                        powershell '''
                            $ErrorActionPreference = 'Stop'
                            Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
                            Install-Module -Name Pester -RequiredVersion 6.3.0 -Scope CurrentUser -Force -SkipPublisherCheck
                            ./Tests/Invoke-Tests.ps1 -TestType All -Environment CI
                        '''
                    }
                    post {
                        always {
                            junit 'Tests/Results/TestResults*.xml'
                        }
                    }
                }

                stage('PowerShell 7') {
                    agent { label 'pwsh' }
                    steps {
                        pwsh '''
                            $ErrorActionPreference = 'Stop'
                            Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository
                            ./Tests/Invoke-Tests.ps1 -TestType All -Environment CI -CodeCoverage
                        '''
                    }
                    post {
                        always {
                            junit 'Tests/Results/TestResults*.xml'
                            publishCoverage adapters: [jacocoAdapter('Tests/Results/Coverage*.xml')]
                        }
                    }
                }
            }
        }

        stage('Security Scan') {
            agent { label 'pwsh' }
            steps {
                pwsh './Tests/Invoke-Tests.ps1 -TestType Security -Environment CI'
            }
        }

        stage('Deploy') {
            when {
                branch 'main'
            }
            agent { label 'pwsh' }
            steps {
                pwsh '''
                    # Deployment logic
                    Write-Host 'Deploying to PowerShell Gallery...'
                '''
            }
        }
    }

    post {
        always {
            emailext(
                to: '${DEFAULT_RECIPIENTS}',
                subject: '${PROJECT_NAME} - Build ${BUILD_NUMBER} - ${BUILD_STATUS}',
                body: '''${PROJECT_NAME} - Build ${BUILD_NUMBER} - ${BUILD_STATUS}

Test Results:
Total Tests: ${TEST_COUNTS,var="total"}
Failed Tests: ${TEST_COUNTS,var="fail"}
Passed Tests: ${TEST_COUNTS,var="pass"}
Skipped Tests: ${TEST_COUNTS,var="skip"}

Build URL: ${BUILD_URL}
'''
            )
        }
    }
}
```

After every run, the `post` block sends a summary of the build and of the test counts by e-mail. The
coverage step publishes the JaCoCo report. The coverage plugin that is installed decides which step
does this.

### GitLab CI

```yaml
stages:
  - test
  - security
  - deploy

variables:
  POWERSHELL_TELEMETRY_OPTOUT: "1"

.powershell_template: &powershell_template
  before_script:
    - pwsh -NoProfile -Command "Install-PSResource -Name Pester -Version 6.3.0 -TrustRepository"

# GitLab needs JUnit for test results and Cobertura for coverage. Pester 6 writes both: set
# TestResult.OutputFormat = 'JUnitXml' and CodeCoverage.OutputFormat = 'Cobertura' in
# Tests/PesterConfiguration.CI.psd1.
#
# Container images: the mcr.microsoft.com/powershell images are deprecated. PowerShell now ships
# inside the .NET SDK images: mcr.microsoft.com/dotnet/sdk:10.0 carries PowerShell 7.6 (.NET 10
# LTS). Microsoft publishes these for development and testing only. Build and maintain your own
# image for production pipelines.
test:windows:
  stage: test
  image: mcr.microsoft.com/dotnet/sdk:10.0-windowsservercore-ltsc2022
  <<: *powershell_template
  script:
    - pwsh -NoProfile -File ./Tests/Invoke-Tests.ps1 -TestType Unit -Environment CI -CodeCoverage
  artifacts:
    when: always
    reports:
      junit: Tests/Results/TestResults*.xml
      coverage_report:
        coverage_format: cobertura
        path: Tests/Results/Coverage*.xml
    paths:
      - Tests/Results/
    expire_in: 1 week
  coverage: '/Code Coverage: (\d+\.?\d*)%/'

test:linux:
  stage: test
  image: mcr.microsoft.com/dotnet/sdk:10.0
  <<: *powershell_template
  script:
    # This job measures no coverage, so it can run in parallel.
    - pwsh -NoProfile -File ./Tests/Invoke-Tests.ps1 -TestType Unit -Tag CrossPlatform -Environment CI -Parallel
  artifacts:
    when: always
    reports:
      junit: Tests/Results/TestResults*.xml

security:
  stage: security
  image: mcr.microsoft.com/dotnet/sdk:10.0-windowsservercore-ltsc2022
  <<: *powershell_template
  script:
    - pwsh -NoProfile -File ./Tests/Invoke-Tests.ps1 -TestType Security -Environment CI
  allow_failure: false

deploy:
  stage: deploy
  image: mcr.microsoft.com/dotnet/sdk:10.0-windowsservercore-ltsc2022
  script:
    - pwsh -NoProfile -Command "Write-Host 'Deploying to PowerShell Gallery...'"
  only:
    - main
  when: manual
```

The `coverage:` pattern reads the figure from the line `Code Coverage: <figure>%` that the runner
prints in its summary. GitLab shows the figure on the merge request. The pattern reads the line of
the runner, not the output of Pester.

Before you use an image, check which PowerShell version it contains. When the version is too old,
the `#requires` line of the script fails the job.

As in Azure Pipelines, the deployment jobs of Jenkins and GitLab run from the main branch after the
tests. For a module that is published, CIC-08 is narrower: only from a tagged release.

## Shared Settings

Set the same environment variables in every CI pipeline:

```powershell
# Common environment variables for CI
$env:POWERSHELL_TELEMETRY_OPTOUT = '1'
$env:PESTER_CI_MODE = 'true'
$env:CODE_COVERAGE_ENABLED = 'true'
$env:TEST_RESULTS_PATH = './Tests/Results'
```

With `POWERSHELL_TELEMETRY_OPTOUT`, PowerShell sends no telemetry from the build agent. Pester does
not read the other three variables. They are shared names for the scripts of the CI pipeline. Set
the Pester version in one variable, `PESTER_VERSION`, as the GitHub Actions workflow does.

Collect the reports with the same patterns in every CI pipeline:

```powershell
# Standard artifact patterns
$artifacts = @{
    TestResults = './Tests/Results/TestResults*.xml'
    CodeCoverage = './Tests/Results/Coverage*.xml'
    TestMetrics = './Tests/Results/TestMetrics*.json'
    TestReports = './Tests/Results/TestReport*.html'
}
```

## Report Formats

| CI system | Test result format | Coverage format |
| --- | --- | --- |
| GitHub Actions | `NUnitXml`, shown with `dorny/test-reporter`. Alternative: any format, uploaded as an artifact. | `JaCoCo` |
| Azure Pipelines | `NUnitXml`, published with `PublishTestResults@2` | `JaCoCo` or `Cobertura`, published with `PublishCodeCoverageResults@2` |
| GitLab CI | `JUnitXml` | `Cobertura` |
| Jenkins | `JUnitXml`, published with the `junit` step of the JUnit plugin | `JaCoCo` or `Cobertura`, depending on the plugin |
| Codecov | Any | `JaCoCo` or `Cobertura` |

Pester writes one test result format for each run. To write a second one, convert the result object
with `Export-NUnitReport` or `Export-JUnitReport`. See
[Pester Configuration Guide](./pester-configuration.md#test-results).

Pester 6 removed the `CoverageGutters` format. Every coverage report is now relative to the
repository root, so the plain `JaCoCo` format works with the Coverage Gutters extension.

Paths inside a coverage report are relative to `CodeCoverage.ReportRoot`, which defaults to
`Run.RepoRoot`. Set `ReportRoot` in these cases:

- The CI system checks out to a subfolder.
- The CI system expects paths relative to another folder.

## Failing Correctly

To fail, a script of a CI pipeline throws. It sets `$ErrorActionPreference = 'Stop'` at the top
(CIC-05).

```powershell
# Compliant
if ($null -eq $result -or $result.PassedCount + $result.FailedCount -eq 0) {
    throw 'Pester ran no tests.'
}

# Non-compliant: Write-Error ends the script under 'Stop', so the exit statement is never reached,
# and without 'Stop' the pattern depends on every caller checking the exit code.
if ($result.FailedCount -gt 0) {
    Write-Error "$($result.FailedCount) test(s) failed."
    exit 1
}
```

The gate consists of the analyzer, the unit tests, the security tests, and the coverage figure. When
one of them reports a problem, the CI pipeline of a pull request fails (CIC-01). Do not turn a
failure of the gate into a warning so that a build passes.

Integration tests and performance tests are not a part of the gate. When one of them fails, its step
writes a warning, and the build continues. Those tests depend on external resources and on the load
of the runner. The alternative is that they fail the build as well. Use one of these ways:

- Call the runner without `-PassThru`.
- When tests need resources that a pull request build does not have, put them in a separate
  workflow. That workflow fails when they fail.

`Invoke-Pester` sets `$LASTEXITCODE` to the number of failures. The `pwsh` shell of GitHub Actions
fails a step whose last exit code is not zero. Before the script acts on the failure that the
variable reports, do not reset the variable (CIC-05). The gate throws. The two steps that only warn
reset the variable after they write the warning.

## Parallel Runs and Coverage in CI

Pester 6 has a parallel runner, `Run.Parallel`. `Run.Container` passes data to test files and does
not run them in parallel. This was measured on 6.3.0 with three containers that each took two
seconds. They ran one after another in the calling runspace in nine seconds, and in three seconds
with `Run.Parallel` set.

```powershell
$configuration = New-PesterConfiguration
$configuration.Run.Path = $testRoot
$configuration.Run.Parallel = $true
$configuration.Run.ParallelThrottleLimit = 4
```

Containers with data still work, and they also run in parallel. The data of each file reaches its
worker:

```powershell
$configuration.Run.Container = @(
    New-PesterContainer -Path $testRoot -Data @{ Environment = 'CI' }
)
$configuration.Run.Parallel = $true
```

Two jobs are the default:

- A parallel job without coverage, for feedback.
- A sequential job with the coverage gate.

A parallel run measures coverage with breakpoints, not with the profiler, so keep the coverage gate
in the sequential job. But do not assume that either is faster. Measure first.

`Run.Parallel` is experimental. For a project that does not enable it, the alternative is the one
sequential job of the gate script. Details are in
[Test Execution Guide](./test-execution.md#parallel-test-execution).

## Settings Files in CI

The script can load Pester settings from a `.psd1` file. A misspelled key in it is then an error
when the script creates the configuration. The build thus fails on such a key without a separate
check. See [Pester Configuration Guide](./pester-configuration.md#checking-what-was-loaded). A seed
that Pester 6.2.0 printed does not replay its order on 6.3.0.

## Checklist

- The workflow installs the tools at fixed versions: Pester 6.3.0 and PSScriptAnalyzer 1.25.0
  (CIC-02).
- The CI pipeline calls one script. The script checks these three conditions (TST-40, TST-42):

  - A test ran.
  - `Result` is `Passed`.
  - Coverage is at least 80 percent.
- A discovery-only job runs first, and the other jobs depend on it.
- A sequential job measures coverage. A parallel job measures none.
- The workflow references every action by a release tag or a full commit ID (CIC-09).
- Only one place names the test folder.
- Every script sets `$ErrorActionPreference = 'Stop'` and throws to fail (CIC-05).
- The workflow has an explicit `permissions` block with the least access that it needs (CIC-07).
- No secret is in the workflow or in the log (CIC-06).
- No job targets a PowerShell version that is past its end-of-support date (CIC-04).
- The workflow uploads the reports even when the run fails.
