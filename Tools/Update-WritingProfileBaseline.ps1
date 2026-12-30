#requires -Version 7.6

<#
.SYNOPSIS
Lowers the baseline of the writing profile check to the counts of the text.

.DESCRIPTION
Runs Test-WritingProfile.ps1 and writes its counts to the baseline, for each file and check whose
count is now lower. It removes a count that is now zero, and a file that no longer exists.

The script does not raise a count. When the text has more findings than the baseline permits, the
script keeps the count of the baseline. It then writes a warning with the name of the file. Correct
the text. When a text moved from one file to another, change the two counts in the baseline
by hand, so that the review shows the change.

When the baseline does not exist, the script creates it with all the counts.

.PARAMETER RepositoryRoot
Folder whose text the script counts. The default is the repository that contains this script.

.PARAMETER BaselinePath
File with the permitted counts. The default is Tools/WritingProfileBaseline.psd1 under RepositoryRoot.

.EXAMPLE
./Tools/Update-WritingProfileBaseline.ps1

Lowers the baseline of this repository after a text was corrected.

.EXAMPLE
./Tools/Update-WritingProfileBaseline.ps1 -WhatIf

Shows if the baseline would change.

.INPUTS
None.

.OUTPUTS
None.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter()]
    [string]$RepositoryRoot = (Split-Path -Path $PSScriptRoot -Parent),

    [Parameter()]
    [string]$BaselinePath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$rootPath = Convert-Path -LiteralPath $RepositoryRoot
if (-not $BaselinePath) {
    $BaselinePath = Join-Path -Path $rootPath -ChildPath 'Tools/WritingProfileBaseline.psd1'
}
$fullBaselinePath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($BaselinePath)
$isNew = -not (Test-Path -LiteralPath $fullBaselinePath -PathType Leaf)
$baseline = if ($isNew) { @{} } else { Import-PowerShellDataFile -LiteralPath $fullBaselinePath }

$testScript = Join-Path -Path $PSScriptRoot -ChildPath 'Test-WritingProfile.ps1'
$findings = & $testScript -RepositoryRoot $rootPath -PassThru

$ordinal = [System.StringComparer]::Ordinal
$counts = [System.Collections.Generic.SortedDictionary[string, object]]::new($ordinal)
foreach ($group in $findings | Group-Object -Property File, Check -CaseSensitive) {
    $file = $group.Group[0].File
    $check = $group.Group[0].Check
    $count = $group.Count
    if (-not $isNew) {
        $permitted = 0
        if ($baseline.ContainsKey($file) -and $baseline[$file].ContainsKey($check)) {
            $permitted = $baseline[$file][$check]
        }
        if ($count -gt $permitted) {
            Write-Warning "$file has $count findings of $check, and the baseline permits $permitted."
            $count = $permitted
        }
    }
    if ($count -gt 0) {
        if (-not $counts.ContainsKey($file)) {
            $counts[$file] = [System.Collections.Generic.SortedDictionary[string, int]]::new($ordinal)
        }
        $counts[$file][$check] = $count
    }
}

$lines = @(
    '# The number of findings of Tools/Test-WritingProfile.ps1 that each file is permitted to have.'
    '# Tools/Update-WritingProfileBaseline.ps1 lowers a number after a text is corrected.'
    '@{'
    foreach ($file in $counts.Keys) {
        "    '$($file.Replace("'", "''"))' = @{"
        foreach ($check in $counts[$file].Keys) {
            "        $check = $($counts[$file][$check])"
        }
        '    }'
    }
    '}'
)
$text = ($lines -join "`n") + "`n"

$oldText = ''
if (-not $isNew) {
    $oldText = [System.IO.File]::ReadAllText($fullBaselinePath).Replace("`r`n", "`n")
}
$isChanged = -not [string]::Equals($text, $oldText, [System.StringComparison]::Ordinal)
if ($isChanged -and $PSCmdlet.ShouldProcess($fullBaselinePath, 'Write the baseline')) {
    [System.IO.File]::WriteAllText($fullBaselinePath, $text, [System.Text.UTF8Encoding]::new($false))
}
