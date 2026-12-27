#requires -Version 7.6

<#
.SYNOPSIS
Lists the other git checkouts that are inside a checkout.

.DESCRIPTION
Returns the full path of each folder below Path that has a .git item of its own: a worktree, a
clone, or a submodule. The code in such a folder belongs to another checkout, so a tool that
reads all of Path can omit it. The script does not return Path itself, also when Path is a worktree.
It does not return a checkout inside a returned checkout separately.

When neither Path nor a folder above it has a .git item, Path is not part of a checkout. A clone
below it is then not another checkout, and the script returns nothing.

The script looks for the .git item and does not call git. It does not follow a symbolic link or a
junction. For a folder below Path that the user cannot enter or list, the script writes a warning,
and the search continues with the other folders.

.PARAMETER Path
Folder to search. Wildcard characters are not expanded.

.EXAMPLE
./Tools/Get-NestedCheckout.ps1 -Path .

Lists the worktrees, clones, and submodules inside the current folder.

.INPUTS
None.

.OUTPUTS
System.String. The full path of each checkout, without a separator at its end.
#>
[CmdletBinding()]
[OutputType([string])]
param(
    [Parameter(Mandatory)]
    [string]$Path
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$rootFolder = Get-Item -LiteralPath (Convert-Path -LiteralPath $Path) -Force

# A worktree and a submodule have a file named .git, and a clone has a folder. A folder without one
# gives $false, and no exception: PowerShell adds each caught exception to $Error, and most folders
# have no .git item. With -ErrorAction Stop, a lookup that is refused goes to the try of the search and
# does not read as "not found".
$testCheckout = {
    param([System.IO.DirectoryInfo]$Folder)
    Test-Path -LiteralPath (Join-Path -Path $Folder.FullName -ChildPath '.git') -ErrorAction Stop
}

$ancestor = $rootFolder
while ($null -ne $ancestor -and -not (& $testCheckout -Folder $ancestor)) {
    $ancestor = $ancestor.Parent
}
if ($null -eq $ancestor) {
    return
}

$pendingFolders = [System.Collections.Generic.Queue[System.IO.DirectoryInfo]]::new()
$pendingFolders.Enqueue($rootFolder)
while ($pendingFolders.Count -gt 0) {
    $currentFolder = $pendingFolders.Dequeue()
    $folderPath = $currentFolder.FullName
    $isRoot = [string]::Equals($folderPath, $rootFolder.FullName, [System.StringComparison]::Ordinal)
    $childFolders = @()
    try {
        $isNested = -not $isRoot -and (& $testCheckout -Folder $currentFolder)
        if (-not $isNested -and ($isRoot -or -not $currentFolder.LinkType)) {
            # -Force lists the hidden folders too, because Pester searches them. On Linux and macOS
            # those are all the folders whose name starts with a period, such as .claude.
            $childFolders = @(Get-ChildItem -LiteralPath $folderPath -Directory -Force -ErrorAction Stop)
        }
    } catch {
        # The user may not enter this folder, or may not list it, so it must not stop the caller. A
        # checkout at or below it is not known, and the caller does not leave it out.
        $reason = $_.Exception.GetBaseException().Message
        Write-Warning "The folder '$folderPath' was not searched for checkouts. $reason"
        continue
    }

    if ($isNested) {
        $folderPath
    }

    foreach ($childFolder in $childFolders) {
        if ($childFolder.Name -ne '.git') {
            $pendingFolders.Enqueue($childFolder)
        }
    }
}
