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
junction. A folder below Path that cannot be listed gives a warning, and the search goes on with
the other folders.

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

# A worktree and a submodule have a file named .git, and a clone has a folder.
$testCheckout = {
    param([System.IO.DirectoryInfo]$Folder)
    Test-Path -LiteralPath (Join-Path -Path $Folder.FullName -ChildPath '.git')
}

$ancestor = $rootFolder
while ($null -ne $ancestor -and -not (& $testCheckout -Folder $ancestor)) {
    $ancestor = $ancestor.Parent
}
if ($null -eq $ancestor) {
    return
}

$pendingFolders = [System.Collections.Generic.Stack[System.IO.DirectoryInfo]]::new()
$pendingFolders.Push($rootFolder)
while ($pendingFolders.Count -gt 0) {
    $currentFolder = $pendingFolders.Pop()
    try {
        # -Force lists the hidden folders too, because Pester searches them. On Linux and macOS
        # those are all the folders whose name starts with a period, such as .claude.
        $childFolders = @(Get-ChildItem -LiteralPath $currentFolder.FullName -Directory -Force -ErrorAction Stop)
    } catch {
        # The caller may not read this folder at all, so it must not stop the caller. A checkout
        # below it is not known, and the caller does not leave it out.
        $folderPath = $currentFolder.FullName
        Write-Warning "The folder '$folderPath' was not searched for checkouts. $($_.Exception.Message)"
        continue
    }

    foreach ($childFolder in $childFolders) {
        if ($childFolder.Name -eq '.git') {
            continue
        }

        if (& $testCheckout -Folder $childFolder) {
            $childFolder.FullName
        } elseif (-not $childFolder.LinkType) {
            $pendingFolders.Push($childFolder)
        }
    }
}
