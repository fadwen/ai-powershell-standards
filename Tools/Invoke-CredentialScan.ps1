#requires -Version 7.6

<#
.SYNOPSIS
Scans a git repository for credentials with betterleaks, gitleaks, or trufflehog.

.DESCRIPTION
Runs one of three credential scanners over a repository, and fails when the scanner reports a
finding.

The script downloads the scanner as a release archive, at one fixed version. Before it unpacks the
archive, it compares the SHA-256 of the archive with the value that it has for that version. A
release tag can be moved to other content. The hash then no longer matches.

Before the scan reads the repository, it must find two values that the script makes in a folder
outside the repository. trufflehog ends with exit code 0 for a folder that does not exist. A
configuration can also omit more than was meant. Thus a scan that reports nothing proves nothing by
itself.

The script then scans the repository two times. The history scan reads what each commit of each
branch and tag added. A credential stays in a repository after the commit that removes it. The file
scan reads the files of the checkout. It is necessary because the history scan of gitleaks and of
trufflehog does not read what a merge commit itself added. betterleaks reads that text only with
--include merges, and the script passes that option.

The history scan needs the whole history, so the script fails on a shallow clone.

The file scan leaves out the files of a worktree of the repository that is inside its folder, such
as one under .claude/worktrees. The history scan reads the branch of that worktree. Without the
exception, the file scan reports the same value a second time, at a path that no entry of the
ignore file names. The warning of the run names each such folder. These things stay as they are:

- A file of a worktree that is in no commit is in no scan.
- A worktree without a branch stays in the file scan when no branch and no tag has its commit. A
  scanner that reads a clone of the repository does not read that commit in the history.
- A worktree whose folder was deleted stays in the file scan, also while git still lists it.
- A clone or a submodule inside the folder stays in the file scan, because the history scan does
  not read its commits.
- The checkout nearest to a file decides. A worktree, a clone, or a submodule that stays in the file
  scan does so also inside a worktree that is left out.

The script reports a finding with its place and never with its value. It sends nothing that it finds
to the service that the value seems to belong to. trufflehog runs with --no-verification, and
betterleaks runs with --validate=false and --analyze=false.

betterleaks also takes these things from environment variables whose names start with BETTERLEAKS_:

- A configuration.
- An ignore file.
- A key for its fingerprints.
- The switches for those checks.

gitleaks takes a configuration from GITLEAKS_CONFIG and GITLEAKS_CONFIG_TOML when it is given none.
The script runs each scanner without the variables that start with its name. The files named below
are then all that a scan reads.

A comment on a line does not omit that line. By default, each scanner skips a line that contains its
marker: gitleaks:allow, betterleaks:allow, or trufflehog:ignore. betterleaks also skips a line with
the marker of gitleaks. Such a line is in no count of this script. Thus each scanner runs with the
option that reports the line: --ignore-gitleaks-allow, --no-allow-signatures, or --no-ignore-tag.

To omit a value, use the ignore file or the configuration. The scan counts each value that they
omit.

The script gives each scanner a configuration file and an ignore file from the root of the
repository, when they exist:

  betterleaks   .betterleaks.toml         .betterleaksignore
  gitleaks      .gitleaks.toml            .gitleaksignore
  trufflehog    .trufflehog-exclude.txt   .trufflehogignore

For trufflehog, the configuration is a list of regular expressions, one on each line, for the paths
to omit. trufflehog has no ignore file of its own. This script reads .trufflehogignore, and omits a
finding whose fingerprint is in that file. A fingerprint has the form that gitleaks uses:
commit:file:rule:line for the history, and file:rule:line for the files.

The ignore file of betterleaks names a value and not a place. A line is the SHA-256 of the value, 64
hexadecimal characters, as the scan reports it for a finding. The line omits that value in each
place: in every file, in every commit, and under every rule. betterleaks ignores each other line.
Thus the script fails for such a line, and names it.

Both files come from the commit that is scanned, so a change can omit the finding that it adds. The
scan guards against an accident, not against an author who wants to avoid the scan. Each run that
completes writes a warning, so that the omitted findings stay visible. The warning says how much the
ignore file and the configuration omit, also when that is "nothing". A run in which a scan fails
writes no such warning, because the count would not include what that scan reports. Its error says
why.

For betterleaks and gitleaks, the script does not read the count from the text of the configuration.
That text can write a setting in more than one way. The script scans a second time without the
configuration, and counts the places that only that scan reports, by rule. With -Verbose, the script
names each of those places. The script does not scan a second time for a configuration that contains
only a title and the built-in rules.

.PARAMETER Scanner
The scanner to run: betterleaks, gitleaks, or trufflehog.

.PARAMETER RepositoryPath
The repository to scan. The default is the repository that contains this script.

.PARAMETER ConfigPath
The configuration file of the scanner. The default is the file named in the description, in the root
of the repository. The script omits a default file that does not exist. A path that is passed here
must exist.

.PARAMETER IgnorePath
The file that lists the findings to omit. The default is the file named in the description, in the
root of the repository. The script omits a default file that does not exist. A path that is passed
here must exist. gitleaks also applies the .gitleaksignore in the root of the repository, whatever
file it is given. Thus with gitleaks, the scan fails when a path that is passed here names another
file while that .gitleaksignore exists.

.PARAMETER Version
A version of the scanner other than the one that this script has. It must have the same major
version, because the options of a scanner belong to its major version. Give Sha256 with it.

.PARAMETER Sha256
The SHA-256 of the release archive of Version for this operating system and processor, as the
checksum file of that release gives it.

.PARAMETER ScannerPath
A scanner that is already on this computer. The script then downloads nothing and does not check
a version.

.PARAMETER ToolPath
The folder where the script downloads and unpacks the scanner. The default is a folder under the
temporary folder of the runner or of the system.

.EXAMPLE
./Invoke-CredentialScan.ps1 -Scanner gitleaks

Scans the repository that contains the script with gitleaks, at the version that the script has.

.EXAMPLE
./Invoke-CredentialScan.ps1 -Scanner betterleaks -Version '2.0.3' -Sha256 $env:SCANNER_SHA256

Scans with a version and a hash that the workflow of the project names, so that the project
decides when the scanner changes.

.INPUTS
None.

.OUTPUTS
PowerShellStandards.CredentialFinding. One object for each finding, with Scanner, Source, Rule,
File, Line, Commit, and Fingerprint properties. Source is History or Files. Fingerprint is the
line to add to the ignore file to omit the finding. The script returns the objects before the error
that ends the script when there is a finding.
#>
[CmdletBinding()]
[OutputType('PowerShellStandards.CredentialFinding')]
param(
    [Parameter(Mandatory)]
    [ValidateSet('betterleaks', 'gitleaks', 'trufflehog')]
    [string]$Scanner,

    [Parameter()]
    [string]$RepositoryPath,

    [Parameter()]
    [string]$ConfigPath,

    [Parameter()]
    [string]$IgnorePath,

    [Parameter()]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version,

    [Parameter()]
    [ValidatePattern('^[0-9A-Fa-f]{64}$')]
    [string]$Sha256,

    [Parameter()]
    [string]$ScannerPath,

    [Parameter()]
    [string]$ToolPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# What the script knows about each scanner. The hashes are those of the checksum file of the
# release, for the six archives that the script can use, under the system and the processor.
# Change a version and its hashes together, run the tests, and read what the new version
# reports: its built-in rules belong to the version.
$scanners = @{
    betterleaks = @{
        Version = '2.0.3'
        ReleaseUri = 'https://github.com/betterleaks/betterleaks/releases/download/v{0}'
        Archive = 'betterleaks_{0}_{1}_{2}.{3}'
        Architecture = @{ X64 = 'x64'; Arm64 = 'arm64' }
        WindowsExtension = 'zip'
        ConfigFile = '.betterleaks.toml'
        IgnoreFile = '.betterleaksignore'
        # One key that a specific rule knows, and one quoted password. The second is the rule that
        # a configuration for PowerShell adds exceptions to, so the probe shows that the
        # exceptions did not switch the rule off.
        ProbeRules = 'generic-password', 'stripe-access-token'
        Hashes = @{
            'darwin_arm64' = '66b4ee570aeb0a8183503c89f39c5f619a526756ddc07ceaf67e7903754b7fce'
            'darwin_x64' = '3a6dd8b2ccef0d6afedb5cffa32b5fcdafd19dda249f4df6a7366ab3f3c364a4'
            'linux_arm64' = '8790663ed57553f56aa8b750773c745fc900a5bf88055a224317fea37f096927'
            'linux_x64' = '08300905d9c526a19712779ba05084a734ed9fdcc633da72a8ec4a708a6ba2ac'
            'windows_arm64' = 'c53585ba82ebcf6e04a02e9e0fa79b9742038c8d64d0449659c2ab3559aa95be'
            'windows_x64' = '16a54819cfa171e42f71ff2814ae88c4bd6d29761b53d2c62b0d0b50f059b2f6'
        }
    }
    gitleaks = @{
        Version = '8.30.1'
        ReleaseUri = 'https://github.com/gitleaks/gitleaks/releases/download/v{0}'
        Archive = 'gitleaks_{0}_{1}_{2}.{3}'
        Architecture = @{ X64 = 'x64'; Arm64 = 'arm64' }
        WindowsExtension = 'zip'
        ConfigFile = '.gitleaks.toml'
        IgnoreFile = '.gitleaksignore'
        # Two keys that specific rules know. gitleaks has no rule for a password, and its generic
        # rule depends on how random a value is, which a probe cannot rely on.
        ProbeRules = 'github-pat', 'stripe-access-token'
        Hashes = @{
            'darwin_arm64' = 'b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5'
            'darwin_x64' = 'dfe101a4db2255fc85120ac7f3d25e4342c3c20cf749f2c20a18081af1952709'
            'linux_arm64' = 'e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080'
            'linux_x64' = '551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb'
            'windows_arm64' = 'b95f5e4f5c425cedca7ee203d9afd29597e692c4924a12ed42f970537c72cc0f'
            'windows_x64' = 'd29144deff3a68aa93ced33dddf84b7fdc26070add4aa0f4513094c8332afc4e'
        }
    }
    trufflehog = @{
        Version = '3.101.0'
        ReleaseUri = 'https://github.com/trufflesecurity/trufflehog/releases/download/v{0}'
        Archive = 'trufflehog_{0}_{1}_{2}.{3}'
        Architecture = @{ X64 = 'amd64'; Arm64 = 'arm64' }
        WindowsExtension = 'tar.gz'
        ConfigFile = '.trufflehog-exclude.txt'
        IgnoreFile = '.trufflehogignore'
        ProbeRules = 'Github', 'Stripe'
        Hashes = @{
            'darwin_amd64' = '029a4f24b93f0c5e4854ca47ca9ddbfb28f86d28647ab1e28d6ab4a230cbe5f0'
            'darwin_arm64' = 'd6877745ab92dfec44e80b56c88e32c0605997e680daaf161c1c88200e6a5a8c'
            'linux_amd64' = '6e23e5a51c4be627243c31300c3b00f0aa8582d8de691c6be1d0a0b4e4108b67'
            'linux_arm64' = '24238c8ce1fd697755db00a229378c629e1f99bef43649e26632e845c3dcf0ea'
            'windows_amd64' = 'e14480f3e45136492a464129217e9551bc656ae56fdca553b237b1cc6a09fbdd'
            'windows_arm64' = 'd5ea91fb2fc700ed76300b6c734de936418b0bbdbf1de70b89ac6b5205bd6484'
        }
    }
}
$definition = $scanners[$Scanner]
$isLeaksFamily = $Scanner -ne 'trufflehog'
$isBetterleaks = $Scanner -eq 'betterleaks'

if ($PSBoundParameters.ContainsKey('Version') -ne $PSBoundParameters.ContainsKey('Sha256')) {
    throw 'Version and Sha256 belong together. Give both, or give neither to use the version that this script has.'
}

if (-not (Get-Command -Name git -CommandType Application -ErrorAction SilentlyContinue)) {
    throw 'git was not found. The scan of the history needs it. Install git, or add its folder to PATH.'
}

# --- The repository ----------------------------------------------------------------------------

$startPath = if ($RepositoryPath) { Convert-Path -LiteralPath $RepositoryPath } else { $PSScriptRoot }
# git ends here for a folder outside a repository, for a repository without a work tree, and for a
# repository that git refuses for its owner. The remedy differs, and only the line that git writes
# says which case it is. The message therefore has that line, and the script does not read it.
$topLevelOutput = @(& git -C $startPath rev-parse --show-toplevel 2>&1)
if ($LASTEXITCODE -ne 0) {
    $gitLine = "$($topLevelOutput | Select-Object -First 1)".Trim()
    $problem = "git gave no work tree to scan for '$startPath'. Exit code $LASTEXITCODE."
    $advice = 'Give a folder in the work tree of a git repository as RepositoryPath, or correct what git reports.'
    throw "$problem $advice git wrote: $gitLine"
}
$topLevel = $topLevelOutput |
    Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] } |
    Select-Object -First 1
$repositoryRoot = Convert-Path -LiteralPath $topLevel

$shallow = & git -C $repositoryRoot rev-parse --is-shallow-repository
if ($LASTEXITCODE -ne 0 -or $shallow -ne 'false') {
    $advice = 'In a workflow, check out with fetch-depth: 0.'
    throw "The clone does not have the whole history, so the scan would read a part of it. $advice"
}

# A worktree of this repository inside its folder has the files of a branch that the history scan
# reads. The file scan reads the folder of the repository and all that is below it, so it would
# report a value of that branch a second time, at a path that no entry of an ignore file names. The
# script finds these folders here, and leaves the findings of the file scan in them out. A clone
# or a submodule is not in this list: the history scan does not read its commits.
#
# Two worktrees stay in the file scan, because no history scan is sure to read them:
# - One without a branch whose commit is in no branch and no tag. Only the HEAD of that worktree
#   reaches the commit, and a scanner that reads a clone of the repository does not get it.
# - One that git still lists after its folder was deleted. The path can be a plain folder now.
$worktreeOutput = @(& git -C $repositoryRoot worktree list --porcelain 2>&1)
if ($LASTEXITCODE -ne 0) {
    $gitLine = "$($worktreeOutput | Select-Object -First 1)".Trim()
    throw "git could not list the worktrees of '$repositoryRoot'. Exit code $LASTEXITCODE. git wrote: $gitLine"
}
$directorySeparator = [System.IO.Path]::DirectorySeparatorChar
$rootPrefix = $repositoryRoot.TrimEnd($directorySeparator) + $directorySeparator
# A path is a key that comes from git and from a scanner, so the comparison states its rule (STY-24).
$pathComparison = if ($IsWindows) {
    [System.StringComparison]::OrdinalIgnoreCase
} else {
    [System.StringComparison]::Ordinal
}
$pathComparer = [System.StringComparer]::FromComparison($pathComparison)
# git writes one record for each worktree, and an empty line after it. The first word of a line
# names what the line says: worktree, HEAD, branch, detached, bare, locked, or prunable.
$worktreeRecords = [System.Collections.Generic.List[hashtable]]::new()
$record = @{}
$worktreeLines = @($worktreeOutput | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
foreach ($line in $worktreeLines + '') {
    $text = "$line"
    if ($text.Length -eq 0) {
        if ($record.Count -gt 0) {
            $worktreeRecords.Add($record)
            $record = @{}
        }
        continue
    }
    $word, $rest = $text -split ' ', 2
    $record[$word] = "$rest"
}
# The worktrees that the file scan leaves out, and the ones that stay in it.
$worktreeFolders = [System.Collections.Generic.HashSet[string]]::new($pathComparer)
$scannedFolders = [System.Collections.Generic.HashSet[string]]::new($pathComparer)
foreach ($record in $worktreeRecords) {
    if (-not $record.ContainsKey('worktree')) {
        continue
    }
    # git writes the path with forward slashes on Windows too.
    $worktreePath = [System.IO.Path]::GetFullPath($record['worktree'])
    if (-not $worktreePath.StartsWith($rootPrefix, $pathComparison)) {
        continue
    }

    # A worktree has a .git file, and a clone has a folder with that name. git marks a worktree
    # whose folder was deleted as prunable, but not when it is locked or when a clone is there now.
    $gitFile = Join-Path -Path $worktreePath -ChildPath '.git'
    $isRead = Test-Path -LiteralPath $gitFile -PathType Leaf -ErrorAction Stop
    if ($isRead -and -not $record.ContainsKey('branch')) {
        $isRead = $false
        if ($record.ContainsKey('HEAD')) {
            # A branch or a tag that has the commit of the worktree, if there is one.
            $refArguments = 'for-each-ref', '--count=1', '--contains', $record['HEAD'], 'refs/heads', 'refs/tags'
            $refOutput = @(& git -C $repositoryRoot @refArguments 2>&1)
            if ($LASTEXITCODE -ne 0) {
                $gitLine = "$($refOutput | Select-Object -First 1)".Trim()
                $failure = "Exit code $LASTEXITCODE. git wrote: $gitLine"
                throw "git could not look for the commit of the worktree '$worktreePath'. $failure"
            }
            # git also writes a warning here, for example for a broken ref. It is not a ref.
            $containing = @($refOutput | Where-Object { $_ -isnot [System.Management.Automation.ErrorRecord] })
            $isRead = $containing.Count -gt 0
        }
    }

    $folder = $worktreePath.Substring($rootPrefix.Length).Replace('\', '/').TrimEnd('/')
    $null = if ($isRead) { $worktreeFolders.Add($folder) } else { $scannedFolders.Add($folder) }
}
Write-Verbose "Worktrees inside the repository: $($worktreeFolders -join ', ')."

# A path that the caller names must exist. The script uses a default only when the file is there.
$resolveOptionalFile = {
    param([string]$GivenPath, [string]$DefaultName, [string]$Label)

    if ($GivenPath) {
        if (-not (Test-Path -LiteralPath $GivenPath -PathType Leaf)) {
            throw "The $Label file '$GivenPath' does not exist."
        }
        return Convert-Path -LiteralPath $GivenPath
    }

    $defaultPath = Join-Path -Path $repositoryRoot -ChildPath $DefaultName
    if (Test-Path -LiteralPath $defaultPath -PathType Leaf) {
        return $defaultPath
    }
    return $null
}
$configArguments = @{ GivenPath = $ConfigPath; DefaultName = $definition.ConfigFile; Label = 'configuration' }
$configFile = & $resolveOptionalFile @configArguments
$ignoreArguments = @{ GivenPath = $IgnorePath; DefaultName = $definition.IgnoreFile; Label = 'ignore' }
$ignoreFile = & $resolveOptionalFile @ignoreArguments
Write-Verbose "Repository: $repositoryRoot. Configuration: $configFile. Ignore file: $ignoreFile."

# gitleaks applies the .gitleaksignore of the folder that it scans besides the file that it is
# given. With another file named, what the one in the root omits would be in no count.
if ($Scanner -eq 'gitleaks' -and $ignoreFile) {
    $rootIgnoreFile = Join-Path -Path $repositoryRoot -ChildPath $definition.IgnoreFile
    $hasRootIgnoreFile = Test-Path -LiteralPath $rootIgnoreFile -PathType Leaf
    if ($hasRootIgnoreFile -and (Convert-Path -LiteralPath $rootIgnoreFile) -ne $ignoreFile) {
        $problem = "gitleaks also applies '$rootIgnoreFile', besides the ignore file that IgnorePath names"
        $advice = 'Keep the entries in one of the two files, and remove the other file or omit IgnorePath.'
        throw "$problem. This scan would not count what '$rootIgnoreFile' omits. $advice"
    }
}

# The script compares the major version before it reads anything that belongs to one major version,
# so a project that still names another one gets this error first, and all of what changes with it.
$scannerVersion = if ($Version) { $Version } else { $definition.Version }
if (-not $ScannerPath -and $scannerVersion.Split('.')[0] -ne $definition.Version.Split('.')[0]) {
    $known = "This script is written for $Scanner $($definition.Version.Split('.')[0]).x"
    $problem = "$known, whose options it uses. Version $scannerVersion has another major version."
    $advice = 'Change the version and the hash together where the project names them.'
    if ($isBetterleaks -and $scannerVersion.Split('.')[0] -eq '1') {
        $files = "the $($definition.ConfigFile) nor the $($definition.IgnoreFile)"
        $together = "betterleaks 2 reads neither $files of betterleaks 1, so those two files change with them"
        $advice = "$advice $together. The powershell-credential-scan skill of the standards has the steps."
    }
    throw "$problem $advice"
}

# betterleaks reads one SHA-256 of a value on a line of its ignore file. It passes over any other
# line with a warning, which a scan that then finds nothing would never show. A fingerprint in
# the form of betterleaks 1, which named a place, is such a line.
if ($isBetterleaks -and $ignoreFile) {
    $lineNumber = 0
    $unreadLines = @(
        foreach ($line in Get-Content -LiteralPath $ignoreFile) {
            $lineNumber++
            $entry = $line.Trim()
            if ($entry -and -not $entry.StartsWith('#') -and $entry -notmatch '^[0-9a-fA-F]{64}$') {
                $lineNumber
            }
        }
    )
    if ($unreadLines.Count -gt 0) {
        $ignoreName = Split-Path -Path $ignoreFile -Leaf
        $problem = "betterleaks does not read line $($unreadLines -join ', ') of $ignoreName"
        $form = 'A line is the SHA-256 of a value, 64 hexadecimal characters, with nothing else on it'
        $advice = 'Remove the line, run the scan, and add the fingerprint that it reports for the finding.'
        throw "$problem. $form. $advice"
    }
}

$temporaryRoot = if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [System.IO.Path]::GetTempPath() }
$workPath = Join-Path -Path $temporaryRoot -ChildPath "credential-scan-$([guid]::NewGuid().ToString('N'))"
$null = New-Item -Path $workPath -ItemType Directory -Force

try {
    # --- The scanner ---------------------------------------------------------------------------

    if ($ScannerPath) {
        $executable = Convert-Path -LiteralPath $ScannerPath
    } else {
        $system = if ($IsWindows) { 'windows' } elseif ($IsMacOS) { 'darwin' } else { 'linux' }
        $processor = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
        if (-not $definition.Architecture.ContainsKey($processor)) {
            throw "$Scanner is not downloaded for the processor architecture $processor. Give ScannerPath."
        }
        $extension = if ($IsWindows) { $definition.WindowsExtension } else { 'tar.gz' }
        $architecture = $definition.Architecture[$processor]
        $archiveName = $definition.Archive -f $scannerVersion, $system, $architecture, $extension

        $expectedHash = $Sha256
        $hashKey = "$($system)_$architecture"
        if (-not $expectedHash -and $definition.Hashes.ContainsKey($hashKey)) {
            $expectedHash = $definition.Hashes[$hashKey]
        }
        if (-not $expectedHash) {
            throw "This script has no SHA-256 for $archiveName. Give Version and Sha256, or ScannerPath."
        }

        $toolRoot = if ($ToolPath) { $ToolPath } else { Join-Path -Path $workPath -ChildPath 'tool' }
        $null = New-Item -Path $toolRoot -ItemType Directory -Force
        $toolRoot = Convert-Path -LiteralPath $toolRoot
        $archivePath = Join-Path -Path $toolRoot -ChildPath $archiveName
        $downloadUri = "$($definition.ReleaseUri -f $scannerVersion)/$archiveName"
        Write-Verbose "Downloading $downloadUri"
        $savedProgress = $ProgressPreference
        $ProgressPreference = 'SilentlyContinue'
        try {
            Invoke-WebRequest -Uri $downloadUri -OutFile $archivePath
        } finally {
            $ProgressPreference = $savedProgress
        }

        $actualHash = (Get-FileHash -LiteralPath $archivePath -Algorithm SHA256).Hash
        if ($actualHash -ne $expectedHash) {
            Remove-Item -LiteralPath $archivePath -Force
            $difference = "The SHA-256 of $archiveName is $actualHash. The expected value is $expectedHash."
            throw "$difference Nothing was unpacked."
        }

        if ($archiveName.EndsWith('.zip')) {
            [System.IO.Compression.ZipFile]::ExtractToDirectory($archivePath, $toolRoot, $true)
        } else {
            $archiveStream = [System.IO.File]::OpenRead($archivePath)
            $gzipStream = $null
            try {
                $decompress = [System.IO.Compression.CompressionMode]::Decompress
                $gzipStream = [System.IO.Compression.GZipStream]::new($archiveStream, $decompress)
                [System.Formats.Tar.TarFile]::ExtractToDirectory($gzipStream, $toolRoot, $true)
            } finally {
                if ($null -ne $gzipStream) {
                    $gzipStream.Dispose()
                }
                $archiveStream.Dispose()
            }
        }

        $executableName = if ($IsWindows) { "$Scanner.exe" } else { $Scanner }
        $executable = Join-Path -Path $toolRoot -ChildPath $executableName
        if (-not (Test-Path -LiteralPath $executable -PathType Leaf)) {
            throw "$archiveName does not contain $executableName."
        }
        if (-not $IsWindows) {
            & chmod +x $executable
            if ($LASTEXITCODE -ne 0) {
                throw "chmod could not make $executable executable. Exit code $LASTEXITCODE."
            }
        }
    }
    Write-Verbose "Scanner: $executable"

    # Runs the scanner in a folder and returns its exit code and its output as text. The output of
    # trufflehog contains every value it found, so this script never writes it anywhere.
    $invokeScanner = {
        param([string]$WorkingDirectory, [string[]]$Arguments)

        # betterleaks takes a configuration, an ignore file, a key for its fingerprints, and the
        # switches for validation from environment variables, and gitleaks takes a configuration
        # from one when it is given none. A value that a scanner omits that way is in no count of
        # this script, so the scanner runs without the variables that start with its name.
        $savedVariables = @{}
        if ($isLeaksFamily) {
            foreach ($variable in Get-ChildItem -Path "Env:$($Scanner.ToUpperInvariant())_*") {
                $savedVariables[$variable.Name] = $variable.Value
            }
        }
        Push-Location -LiteralPath $WorkingDirectory
        try {
            # Remove-Item, because [System.Environment]::SetEnvironmentVariable() with $null leaves
            # a variable with an empty value on PowerShell 7.6.
            foreach ($name in $savedVariables.Keys) {
                Remove-Item -LiteralPath "Env:$name"
            }
            $lines = @(& $executable @Arguments 2>&1 | ForEach-Object { "$_" })
            $exitCode = $LASTEXITCODE
        } finally {
            Pop-Location
            foreach ($name in $savedVariables.Keys) {
                Set-Item -LiteralPath "Env:$name" -Value $savedVariables[$name]
            }
        }

        @{ ExitCode = $exitCode; Lines = $lines }
    }

    # What a scan that could not run said, without anything that a scanner found.
    $getFailureText = {
        param([string[]]$Lines)

        $messages = if ($isLeaksFamily) {
            # With --redact the output of these two contains no value. The script removes color
            # codes.
            $Lines | ForEach-Object { $_ -replace "`e\[[0-9;]*m", '' } | Where-Object { $_.Trim() }
        } else {
            foreach ($line in $Lines) {
                if ($line -notlike '{*') {
                    $line
                    continue
                }
                try {
                    $entry = $line | ConvertFrom-Json -ErrorAction Stop
                } catch [System.ArgumentException] {
                    # Not a JSON line after all, so it cannot be a finding. The script omits it all
                    # the same.
                    continue
                }
                if ($entry.PSObject.Properties['level'] -and $entry.level -eq 'error') {
                    $entry.msg
                }
            }
        }

        (@($messages) | Select-Object -Last 5) -join ' '
    }

    # --- The ignore list of trufflehog, which this script applies ------------------------------

    $ignoredFingerprints = [System.Collections.Generic.HashSet[string]]::new()
    if (-not $isLeaksFamily -and $ignoreFile) {
        foreach ($line in Get-Content -LiteralPath $ignoreFile) {
            $entry = $line.Trim()
            if ($entry -and -not $entry.StartsWith('#')) {
                $null = $ignoredFingerprints.Add($entry)
            }
        }
    }

    # trufflehog reads the .git folder as files unless the exclude file omits it, and would report
    # there what the history scan already reports. The script adds the paths that the project omits.
    $excludeFile = $null
    if (-not $isLeaksFamily) {
        $excludeLines = @(
            '(^|[\\/])\.git[\\/]'
            if ($configFile) {
                Get-Content -LiteralPath $configFile |
                    Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith('#') }
            }
        )
        $excludeFile = Join-Path -Path $workPath -ChildPath 'exclude-paths.txt'
        Set-Content -LiteralPath $excludeFile -Value $excludeLines -Encoding utf8NoBOM
    }

    # Runs one scan and returns its findings and, when it could not run, the reason.
    $invokeScan = {
        param(
            [string]$Source,
            [string]$WorkingDirectory,
            [string]$Target,
            [string]$ConfigurationPath = $configFile
        )

        $findings = [System.Collections.Generic.List[object]]::new()
        $failure = $null
        $ignoredCount = 0
        $reportPath = Join-Path -Path $workPath -ChildPath "report-$([guid]::NewGuid().ToString('N')).json"
        if ($isBetterleaks) {
            # The file scan reads a .git folder as files, and would report there what the history
            # scan reports. No option omits a path, so the script gives the scan every item of the
            # folder but that one.
            $targets = @($Target)
            if ($Source -eq 'Files') {
                $targets = @(
                    Get-ChildItem -LiteralPath $WorkingDirectory -Force |
                        Where-Object -Property Name -NE -Value '.git' |
                        ForEach-Object { "./$($_.Name)" }
                )
            }
            # --exit-code 3 tells a finding from a failure: the scanner ends with 1 when it cannot
            # run. --redact keeps every value out of the report and the output. The scanner reads a
            # merge commit only with --include merges.
            $arguments = @(
                if ($Source -eq 'History') {
                    'git', $Target
                    '--include', 'merges'
                } else {
                    'fs'
                    $targets
                }
                '--exit-code', '3'
                '--redact'
                '--silent'
                '--no-color'
                '--log-level', 'error'
                '--validate=false'
                '--analyze=false'
                # The scanner then reports a line with an allow marker as any other line.
                '--no-allow-signatures'
                '--output', $reportPath
                if ($ConfigurationPath) {
                    '--config', $ConfigurationPath
                }
                if ($ignoreFile) {
                    '--ignore-file', $ignoreFile
                }
            )
            if ($targets.Count -eq 0) {
                # A folder that contains nothing but .git has no file to scan. Without a path the
                # scanner would read the folder, .git included.
                $run = @{ ExitCode = 0; Lines = @() }
            } else {
                $run = & $invokeScanner -WorkingDirectory $WorkingDirectory -Arguments $arguments
            }
            if ($run.ExitCode -notin 0, 3) {
                $failure = "Exit code $($run.ExitCode). $(& $getFailureText -Lines $run.Lines)"
            } elseif (Test-Path -LiteralPath $reportPath) {
                $report = Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json
                # A report can contain findings of a scan that did not read everything.
                $state = [string]$report.scan.state
                if ($state -ne 'complete') {
                    $failure = "The report gives the state of the scan as '$state', not as complete."
                }
                foreach ($item in $report.findings) {
                    $commit = $item.attributes.PSObject.Properties['git.sha']
                    $file = ([string]$item.location.path).Replace('\', '/') -replace '^\./', ''
                    $findings.Add([PSCustomObject]@{
                            PSTypeName = 'PowerShellStandards.CredentialFinding'
                            Scanner = $Scanner
                            Source = $Source
                            Rule = $item.rule_id
                            File = $file
                            Line = $item.location.start_line
                            Commit = if ($null -ne $commit) { [string]$commit.Value } else { '' }
                            # The SHA-256 of the value, which is the line that the ignore file takes.
                            Fingerprint = $item.match.fingerprint
                        })
                }
            } elseif ($run.ExitCode -eq 0 -and $targets.Count -gt 0) {
                # Without a report the state of the scan is not known.
                $failure = 'The scanner wrote no report.'
            }

            # The scanner applies the ignore file itself, so exit code 3 means that a finding is
            # left. When the report then has none, the script did not read it, and the scan
            # must not pass for that.
            if (-not $failure -and $run.ExitCode -eq 3 -and $findings.Count -eq 0) {
                $failure = 'The scanner ended with the exit code for a finding, and its report has none.'
            }
        } elseif ($isLeaksFamily) {
            $command = if ($Source -eq 'History') { 'git' } else { 'dir' }
            # --exit-code 3 tells a finding from a failure: gitleaks ends with 1 when it cannot
            # run. --redact keeps every value out of the report and the output.
            $arguments = @(
                $command, $Target
                '--exit-code', '3'
                '--redact'
                '--no-banner'
                '--no-color'
                '--log-level', 'error'
                '--report-format', 'json'
                '--report-path', $reportPath
                # The scanner then reports a line with an allow marker as any other line.
                '--ignore-gitleaks-allow'
                if ($ConfigurationPath) {
                    '--config', $ConfigurationPath
                }
                if ($ignoreFile) {
                    '--gitleaks-ignore-path', $ignoreFile
                }
            )
            $run = & $invokeScanner -WorkingDirectory $WorkingDirectory -Arguments $arguments
            if ($run.ExitCode -notin 0, 3) {
                $failure = "Exit code $($run.ExitCode). $(& $getFailureText -Lines $run.Lines)"
            } elseif (Test-Path -LiteralPath $reportPath) {
                foreach ($item in @(Get-Content -LiteralPath $reportPath -Raw | ConvertFrom-Json)) {
                    $findings.Add([PSCustomObject]@{
                            PSTypeName = 'PowerShellStandards.CredentialFinding'
                            Scanner = $Scanner
                            Source = $Source
                            Rule = $item.RuleID
                            File = $item.File
                            Line = $item.StartLine
                            Commit = $item.Commit
                            Fingerprint = $item.Fingerprint
                        })
                }
            }

            # The scanner applies the ignore file itself, so exit code 3 means that a finding is
            # left. When the report then has none, the scanner did not write it or the script
            # did not read it, and the scan must not pass for that.
            if (-not $failure -and $run.ExitCode -eq 3 -and $findings.Count -eq 0) {
                $failure = 'The scanner ended with the exit code for a finding, and its report has none.'
            }
        } else {
            # --fail gives exit code 183 for a finding. --fail-on-scan-errors gives 1 for a source
            # that the scanner cannot read, which is exit code 0 without it.
            $arguments = @(
                if ($Source -eq 'History') {
                    'git', $Target
                } else {
                    'filesystem', $Target
                }
                '--exclude-paths', $excludeFile
                '--no-update'
                '--no-verification'
                # The scanner then reports a line with an ignore marker as any other line.
                '--no-ignore-tag'
                '--json'
                '--fail'
                '--fail-on-scan-errors'
            )
            $run = & $invokeScanner -WorkingDirectory $WorkingDirectory -Arguments $arguments
            if ($run.ExitCode -notin 0, 183) {
                $failure = "Exit code $($run.ExitCode). $(& $getFailureText -Lines $run.Lines)"
            } else {
                $readCount = 0
                foreach ($line in $run.Lines) {
                    if ($line -notlike '{*"DetectorName"*') {
                        continue
                    }
                    $readCount++
                    $item = $line | ConvertFrom-Json
                    $data = $item.SourceMetadata.Data
                    $place = if ($data.PSObject.Properties['Git']) { $data.Git } else { $data.Filesystem }
                    $file = [string]$place.file
                    if ([System.IO.Path]::IsPathRooted($file)) {
                        $file = [System.IO.Path]::GetRelativePath($WorkingDirectory, $file)
                    }
                    $file = $file.Replace('\', '/') -replace '^\./', ''
                    $commit = if ($place.PSObject.Properties['commit']) { [string]$place.commit } else { '' }
                    $fingerprint = "$($file):$($item.DetectorName):$($place.line)"
                    if ($commit) {
                        $fingerprint = "$($commit):$fingerprint"
                    }
                    if ($ignoredFingerprints.Contains($fingerprint)) {
                        $ignoredCount++
                        continue
                    }
                    $findings.Add([PSCustomObject]@{
                            PSTypeName = 'PowerShellStandards.CredentialFinding'
                            Scanner = $Scanner
                            Source = $Source
                            Rule = $item.DetectorName
                            File = $file
                            Line = $place.line
                            Commit = $commit
                            Fingerprint = $fingerprint
                        })
                }

                # This script applies the ignore list, so exit code 183 with no finding in the
                # output means that the script did not read the output.
                if ($run.ExitCode -eq 183 -and $readCount -eq 0) {
                    $failure = 'The scanner ended with the exit code for a finding, and its output has none.'
                }
            }
        }

        # The findings in a worktree are left out after each check of the exit code above, so
        # that a report that the script could not read still fails the scan.
        if ($Source -eq 'Files' -and $worktreeFolders.Count -gt 0) {
            $keptFindings = [System.Collections.Generic.List[object]]::new()
            foreach ($finding in $findings) {
                $findingFile = ([string]$finding.File).Replace('\', '/') -replace '^\./', ''
                # The checkout nearest to the file decides. A worktree that is left out can have
                # inside it a worktree that stays in the scan, a clone, or a submodule. The history
                # scan does not read the commits of those.
                $inWorktree = $false
                $folder = $findingFile
                while (($end = $folder.LastIndexOf('/')) -gt 0) {
                    $folder = $folder.Substring(0, $end)
                    $inWorktree = $worktreeFolders.Contains($folder)
                    if ($inWorktree -or $scannedFolders.Contains($folder)) {
                        break
                    }
                    $gitItem = [System.IO.Path]::Combine($repositoryRoot, $folder, '.git')
                    if (Test-Path -LiteralPath $gitItem -ErrorAction Stop) {
                        break
                    }
                }
                if (-not $inWorktree) {
                    $keptFindings.Add($finding)
                }
            }
            $findings = $keptFindings
        }

        @{ Findings = $findings; Failure = $failure; IgnoredCount = $ignoredCount }
    }

    # --- The probe -----------------------------------------------------------------------------

    # The script puts the values together from parts, so that no file of the repository contains
    # one, this script included. There are four values of each form, because a scanner omits a
    # random value now and then: trufflehog 3.101.0 did not report 0 to 6 of 1,500 values of the
    # first form and 1 to 6 of 1,500 of the second, in twelve runs. A rule that reports one of its
    # four values has shown that it works.
    $probePath = Join-Path -Path $workPath -ChildPath 'probe'
    $null = New-Item -Path $probePath -ItemType Directory -Force
    $probeLines = foreach ($index in 1..4) {
        $randomBytes = [System.Security.Cryptography.RandomNumberGenerator]::GetBytes(96)
        $randomText = [System.Convert]::ToBase64String($randomBytes) -replace '[^A-Za-z0-9]', ''
        'key: ' + 'sk_' + 'live_' + $randomText.Substring(0, 32)
        'token: ' + 'gh' + 'p_' + $randomText.Substring(32, 36)
        'password = "{0}"' -f [guid]::NewGuid().ToString('N')
    }
    $probeFile = Join-Path -Path $probePath -ChildPath 'probe.txt'
    Set-Content -LiteralPath $probeFile -Value $probeLines -Encoding ascii

    $probe = & $invokeScan -Source 'Files' -WorkingDirectory $probePath -Target '.'
    if ($probe.Failure) {
        throw "The scan of the probe failed. $($probe.Failure)"
    }
    $probeRules = @($probe.Findings | ForEach-Object { $_.Rule } | Sort-Object -Unique)
    $missingRules = @($definition.ProbeRules | Where-Object { $_ -notin $probeRules })
    if ($missingRules.Count -gt 0) {
        $found = if ($probeRules.Count -gt 0) { $probeRules -join ', ' } else { 'nothing' }
        $expected = $definition.ProbeRules -join ', '
        $problem = "The scan of the probe reported $found. It has to report $expected"
        throw "$problem, so the scan cannot be trusted to find a credential. Check the configuration."
    }
    Write-Verbose "The scan found the values of the probe: $($definition.ProbeRules -join ', ')."

    # --- The repository ------------------------------------------------------------------------

    # Both scans run, so that one run shows everything there is to see.
    $problems = [System.Collections.Generic.List[string]]::new()
    $allFindings = [System.Collections.Generic.List[object]]::new()
    $configuredOut = [System.Collections.Generic.List[object]]::new()
    $ignoredTotal = 0

    # The script measures what a configuration of betterleaks or gitleaks omits, and does not read
    # that from the text of the configuration: the same setting can be written as a quoted key, a
    # dotted key, an inline table, or a table header with spaces, each scanner has settings that the
    # other does not know, and a filter of betterleaks is an expression. A second scan without the
    # configuration reports what the built-in rules find, and a place that only that scan reports is
    # one that the configuration omits. A file whose every line is a title, the [extend] header, or
    # useDefault = true omits nothing, so the script does not scan a project with such a file twice.
    #
    # The second scan names a configuration of its own, which contains the built-in rules and
    # nothing else. Without --config, gitleaks reads .gitleaks.toml from the folder that it
    # scans, and the second scan would be the first one again. betterleaks reads no file that
    # it is not given.
    $measureConfiguration = $false
    $builtInRules = Join-Path -Path $workPath -ChildPath 'built-in-rules.toml'
    Set-Content -LiteralPath $builtInRules -Value '[extend]', 'useDefault = true' -Encoding ascii
    if ($isLeaksFamily -and $configFile) {
        $plainLine = '^(?:#.*|title\s*=\s*(?:''[^'']*''|"[^"\\]*")|\[extend\]|useDefault\s*=\s*true)?$'
        $otherLines = @(Get-Content -LiteralPath $configFile | Where-Object { $_.Trim() -notmatch $plainLine })
        $measureConfiguration = $otherLines.Count -gt 0
    }
    $historyTarget = if ($isLeaksFamily) { '.' } else { 'file://' + $repositoryRoot.Replace('\', '/') }
    foreach ($scan in @{ Source = 'History'; Target = $historyTarget }, @{ Source = 'Files'; Target = '.' }) {
        Write-Verbose "$Scanner, $($scan.Source)"
        $result = & $invokeScan -Source $scan.Source -WorkingDirectory $repositoryRoot -Target $scan.Target
        if ($result.Failure) {
            $problems.Add("The scan of the $($scan.Source.ToLowerInvariant()) failed. $($result.Failure)")
        }
        $allFindings.AddRange($result.Findings)
        $ignoredTotal += $result.IgnoredCount
        if (-not $measureConfiguration -or $result.Failure) {
            continue
        }

        $plain = & $invokeScan @scan -WorkingDirectory $repositoryRoot -ConfigurationPath $builtInRules
        if ($plain.Failure) {
            $scanned = "the $($scan.Source.ToLowerInvariant()) without the configuration"
            $problems.Add("The scan of $scanned failed. $($plain.Failure)")
            continue
        }

        # A place counts as reported whichever rule reports it: with a specific rule switched off,
        # a generic rule can still report the same line.
        $reportedPlaces = [System.Collections.Generic.HashSet[string]]::new()
        foreach ($finding in $result.Findings) {
            $null = $reportedPlaces.Add("$($finding.Commit)|$($finding.File)|$($finding.Line)")
        }
        foreach ($finding in $plain.Findings) {
            if (-not $reportedPlaces.Contains("$($finding.Commit)|$($finding.File)|$($finding.Line)")) {
                $configuredOut.Add($finding)
            }
        }
    }

    # --- What the project omits ----------------------------------------------------------------

    # The ignore file and the configuration come from the commit that is scanned, so a change can
    # omit the finding that it adds. Every run that completes says how much is omitted, so that a
    # list that grows shows in the log of the run.
    $leftOut = [System.Collections.Generic.List[string]]::new()
    if ($worktreeFolders.Count -gt 0) {
        $folders = $worktreeFolders -join ', '
        $leftOut.Add("the files of the worktree(s) in $folders, whose commits the history scan reads")
    }
    $countEntries = {
        param([string]$Path)

        $entries = Get-Content -LiteralPath $Path |
            Where-Object { $_.Trim() -and -not $_.TrimStart().StartsWith('#') }
        @($entries).Count
    }
    if ($ignoreFile) {
        $ignoreName = Split-Path -Path $ignoreFile -Leaf
        if ($isBetterleaks) {
            $entryCount = & $countEntries -Path $ignoreFile
            if ($entryCount -gt 0) {
                $leftOut.Add("every place of the value(s) that the $entryCount fingerprint(s) in $ignoreName name")
            }
        } elseif ($isLeaksFamily) {
            $entryCount = & $countEntries -Path $ignoreFile
            if ($entryCount -gt 0) {
                $leftOut.Add("the findings that the $entryCount fingerprint(s) in $ignoreName name")
            }
        } elseif ($ignoredTotal -gt 0) {
            $leftOut.Add("$ignoredTotal finding(s) whose fingerprint is in $ignoreName")
        }
    }
    if ($configFile) {
        $configName = Split-Path -Path $configFile -Leaf
        if ($isLeaksFamily) {
            if ($configuredOut.Count -gt 0) {
                $byRule = $configuredOut | Group-Object -Property Rule | Sort-Object -Property Name |
                    ForEach-Object { '{0} by {1}' -f $_.Count, $_.Name }
                $placeCount = "$($configuredOut.Count) place(s) that $Scanner reports without $configName"
                $leftOut.Add("$placeCount, $($byRule -join ', ')")
                foreach ($finding in $configuredOut) {
                    $values = $configName, $finding.Source, $finding.Rule, $finding.File, $finding.Line
                    Write-Verbose ('Omitted by {0}: {1}, {2} in {3}, line {4}.' -f $values)
                }
            }
        } else {
            $patternCount = & $countEntries -Path $configFile
            if ($patternCount -gt 0) {
                $leftOut.Add("the paths that the $patternCount pattern(s) in $configName match")
            }
        }
    }
} finally {
    Remove-Item -LiteralPath $workPath -Recurse -Force -ErrorAction SilentlyContinue
}

# A run that omitted nothing writes the line too. Without it the log of a passing run is empty, and
# a reader cannot tell a scan that omitted nothing from a step that did nothing. After a failed
# scan the count misses what that scan would have reported, so the script writes no count, and the
# error that follows says why.
if ($problems.Count -eq 0) {
    $summary = if ($leftOut.Count -gt 0) { $leftOut -join '; ' } else { 'nothing' }
    Write-Warning "Omitted from this scan: $summary."
}

$allFindings

if ($allFindings.Count -gt 0) {
    $places = foreach ($finding in $allFindings | Select-Object -First 50) {
        $values = $finding.Source, $finding.Rule, $finding.File, $finding.Line, $finding.Fingerprint
        '  {0}: {1} in {2}, line {3}. Fingerprint: {4}' -f $values
    }
    $count = "$Scanner reported $($allFindings.Count) value(s) that can be credentials."
    $advice = 'Read each one. Revoke a real credential first: a commit that removes it leaves it in the history.'
    $problems.Add((@("$count $advice") + $places) -join "`n")
}
if ($problems.Count -gt 0) {
    throw ($problems -join "`n")
}

# The code above acted on every exit code of a scanner. A scan that passes can still have ended with
# a scanner that reported something: a finding that the ignore list names, or a place that only the
# scan with the built-in rules reports. A job step ends with the exit code that the last program
# left, so a step that runs this script would fail without a message.
$global:LASTEXITCODE = 0

Write-Verbose "$Scanner found no credential in the history or in the files of '$repositoryRoot'."
