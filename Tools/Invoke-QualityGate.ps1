#requires -Version 7.6
#requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

<#
.SYNOPSIS
Runs the repository's tests with code coverage and fails when the result is not good enough.

.DESCRIPTION
Runs every Pester test under RepositoryRoot, and measures the code coverage of the files in
CoveragePath. Fails in each of these cases:

- The Pester result is not 'Passed'.
- No tests ran.
- Coverage is below MinimumCoverage.

CI runs this script. You can run it locally and get the same result.

When RepositoryRoot is in a git checkout, a worktree, a clone, or a submodule inside it is another
checkout. The script does not run the tests of that checkout, and a warning names its
folder.

The tests include these checks:

- The generated instruction files match their sources.
- The PowerShell files of the repository itself pass the compliance check.
- The text of the repository agrees with the writing profile.

Thus this one script is the whole gate.

.PARAMETER RepositoryRoot
Folder whose tests the script runs. The default is the repository that contains this script.

.PARAMETER CoveragePath
Files whose coverage the script measures. The default is the scripts under Tools, standards/examples,
and powershell-standards/Examples. The default omits test files and this script. The negative example,
Documentation/Anti-Patterns/Test-QualityGates.ps1, is in none of these folders.

.PARAMETER MinimumCoverage
Lowest acceptable code coverage, as a percentage. The default is 80.

.EXAMPLE
./Tools/Invoke-QualityGate.ps1

Runs the gate for this repository.

.INPUTS
None.

.OUTPUTS
PowerShellStandards.QualityGateResult. One object with Result, TotalCount, PassedCount,
FailedCount, FailedBlocksCount, FailedContainersCount, and CoveragePercent properties.
#>
[CmdletBinding()]
[OutputType('PowerShellStandards.QualityGateResult')]
param(
    [Parameter()]
    [string]$RepositoryRoot = (Split-Path -Path $PSScriptRoot -Parent),

    [Parameter()]
    [string[]]$CoveragePath,

    [Parameter()]
    [ValidateRange(0, 100)]
    [int]$MinimumCoverage = 80
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$rootPath = Convert-Path -LiteralPath $RepositoryRoot

if (-not $CoveragePath) {
    $coverageFolders = 'Tools', 'standards/examples', 'powershell-standards/Examples'
    # This script runs the tests, so Pester cannot measure the lines of this script from inside the
    # tests. The tests of this script run it in a separate process instead.
    $notMeasured = @('Invoke-QualityGate.ps1')
    $CoveragePath = @(
        foreach ($coverageFolder in $coverageFolders) {
            $folderPath = Join-Path -Path $rootPath -ChildPath $coverageFolder
            if (-not (Test-Path -LiteralPath $folderPath)) {
                continue
            }
            Get-ChildItem -LiteralPath $folderPath -Include '*.ps1', '*.psm1' -File -Recurse |
                Where-Object { $_.Name -notlike '*.Tests.ps1' -and $notMeasured -notcontains $_.Name } |
                ForEach-Object { $_.FullName }
        }
    )
}

$configuration = New-PesterConfiguration
$configuration.Run.Path = $rootPath
# A checkout inside the repository, such as a worktree under .claude/worktrees, contains a second
# copy of each test and each module, and Pester cannot mock in a module that is loaded twice.
$nestedCheckoutScript = Join-Path -Path $PSScriptRoot -ChildPath 'Get-NestedCheckout.ps1'
$nestedCheckouts = @(& $nestedCheckoutScript -Path $rootPath)
if ($nestedCheckouts.Count -gt 0) {
    Write-Warning "The tests of another git checkout are not run: '$($nestedCheckouts -join "', '")'."
}
$configuration.Run.ExcludePath = @(
    foreach ($checkoutPath in $nestedCheckouts) {
        # Pester compares a plain path by its characters and reads any other as a pattern. The
        # script escapes only a path with a wildcard character in it, because a pattern ignores case
        # on Linux.
        if ([WildcardPattern]::ContainsWildcardCharacters($checkoutPath)) {
            [WildcardPattern]::Escape($checkoutPath) + [System.IO.Path]::DirectorySeparatorChar + '*'
        } else {
            $checkoutPath
        }
    }
)
$configuration.Run.PassThru = $true
# A new order on every run exposes a test that passes only after another one has run (TST-46).
$configuration.Run.Shuffle = $true
$configuration.Output.Verbosity = 'Normal'
$configuration.CodeCoverage.Enabled = $CoveragePath.Count -gt 0
$configuration.CodeCoverage.Path = $CoveragePath
$configuration.CodeCoverage.OutputPath = Join-Path -Path $rootPath -ChildPath 'coverage.xml'

# The scopes below this one, which would include every test, inherit strict mode and the error
# preference. Tests must run as they do when a developer calls Invoke-Pester directly, so the script
# sets both back to PowerShell's defaults for the run. Code inside a module under test still sees
# the session's global preference, which CI runners set to 'Stop'; see TST-17.
$result = & {
    Set-StrictMode -Off
    $ErrorActionPreference = 'Continue'
    Invoke-Pester -Configuration $configuration
}

# Invoke-Pester leaves the number of failures in $LASTEXITCODE. This script reports failure by
# throwing below, so the exit code must not fail the caller a second time or mask a pass.
$global:LASTEXITCODE = 0

# With no test files, Pester 6 reports an error of its own and returns nothing.
if ($null -eq $result) {
    # The fixed words come first, so that they stay on one line when the console wraps a long path.
    throw "No tests were run. Pester returned no result for '$rootPath'."
}

$coverage = 0
if ($CoveragePath.Count -gt 0) {
    $coverage = [math]::Round($result.CodeCoverage.CoveragePercent, 2)
}

[PSCustomObject]@{
    PSTypeName = 'PowerShellStandards.QualityGateResult'
    Result = $result.Result
    TotalCount = $result.TotalCount
    PassedCount = $result.PassedCount
    FailedCount = $result.FailedCount
    FailedBlocksCount = $result.FailedBlocksCount
    FailedContainersCount = $result.FailedContainersCount
    CoveragePercent = $coverage
}

if ($result.Result -ne 'Passed') {
    $counts = $result.FailedCount, $result.FailedBlocksCount, $result.FailedContainersCount
    $summary = 'Failed tests: {0}. Failed blocks: {1}. Failed files: {2}.' -f $counts
    $seed = $result.Configuration.Run.ShuffleSeed.Value
    throw "Pester result is '$($result.Result)'. $summary Replay with Run.ShuffleSeed = $seed."
}

if ($result.TotalCount -eq 0) {
    throw "Pester discovered no tests under '$rootPath'."
}

if ($CoveragePath.Count -gt 0 -and $coverage -lt $MinimumCoverage) {
    throw "Code coverage is $coverage percent. The minimum is $MinimumCoverage."
}
