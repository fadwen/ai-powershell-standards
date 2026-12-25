#requires -Version 7.6

<#
.SYNOPSIS
Lists the other git checkouts that are inside a checkout.

.DESCRIPTION
Returns the full path of each folder below Path that has a .git item of its own: a worktree, a
clone, or a submodule. The code in such a folder belongs to another checkout, so a tool that reads
all of Path can leave it out. Path itself is not returned, also when it is a worktree. A checkout
inside one that is returned is not returned separately.

When neither Path nor a folder above it has a .git item, Path is not part of a checkout. A clone
below it is then not another checkout, and nothing is returned.

The script looks for the .git item and does not call git. It does not follow a symbolic link or a
junction. A folder below Path that the user may not enter or list gives a warning, and the search
goes on with the other folders.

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

# A worktree and a submodule have a file named .git, and a clone has a folder. Test-Path is not used,
# because it writes an error of its own for a folder that the user may not enter. Here "not found"
# is an answer, and each other failure goes to the code that asked.
$testCheckout = {
    param([System.IO.DirectoryInfo]$Folder)
    try {
        $null = [System.IO.File]::GetAttributes((Join-Path -Path $Folder.FullName -ChildPath '.git'))
        $true
    } catch [System.IO.FileNotFoundException], [System.IO.DirectoryNotFoundException] {
        # Most folders have no .git item.
        $false
    }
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
