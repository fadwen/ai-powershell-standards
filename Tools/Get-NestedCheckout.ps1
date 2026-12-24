#requires -Version 7.6

<#
.SYNOPSIS
Lists the git checkouts that are inside a folder.

.DESCRIPTION
Returns the full path of each folder below Path that has a .git item of its own: a worktree, a
clone, or a submodule. The code in such a folder belongs to another checkout, so a tool that reads
all of Path leaves it out. Path itself is not returned, also when it is a worktree.

The script looks for the .git item and does not call git. It therefore gives the same answer where
git is not installed and where Path is not in a repository. A folder that cannot be listed is a
terminating error.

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

$rootPath = Convert-Path -LiteralPath $Path

# A worktree and a submodule have a file named .git, and a clone has a folder. -Force also lists the
# hidden folders. On Linux and macOS those are all the folders whose name starts with a period, such
# as .claude, and Pester searches them too.
foreach ($folder in Get-ChildItem -LiteralPath $rootPath -Directory -Recurse -Force) {
    $gitPath = Join-Path -Path $folder.FullName -ChildPath '.git'
    if (Test-Path -LiteralPath $gitPath) {
        $folder.FullName
    }
}
