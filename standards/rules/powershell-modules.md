# PowerShell modules: layout, manifest, loading

These rules apply to `.psm1` and `.psd1` files and to the function files a module loads.

## Rules

- **MOD-01** Lay a module out as a manifest (`ModuleName.psd1`), a root module (`ModuleName.psm1`), a
  `Public` folder for exported functions, and a `Private` folder for internal ones. Put each function
  in its own file, named after the function. Put the tests under `Tests`: either directly in that
  folder, or split into `Unit`, `Integration`, and `Performance` folders.
- **MOD-02** The manifest names every exported function in `FunctionsToExport`. Wildcards MUST NOT be
  used there, and `CmdletsToExport`, `VariablesToExport`, and `AliasesToExport` are `@()` unless the
  module really exports one.
- **MOD-03** A manifest contains only literal values. `GUID` is a real GUID generated once with
  `New-Guid`, and `ModuleVersion` follows semantic versioning.
- **MOD-04** `RequiredModules` lists only modules that the code calls. A dependency MUST NOT be added
  for a feature the module does not use.
- **MOD-05** The root module sets strict mode, then dot-sources `Classes`, `Private`, and `Public` in
  that order, and fails the import when any file fails to load.
- **MOD-06** A module MUST NOT do work when it is imported beyond loading its files: no network calls,
  no prompts, no changes to the session outside the module.
- **MOD-07** A function MUST NOT be exported only so that a test can reach it. Tests reach private
  functions with `InModuleScope`.
- **MOD-08** The root module starts with a `#Requires -Version` line that matches the manifest's
  `PowerShellVersion`.
- **MOD-09** The module name follows PowerShell naming conventions, and its noun is singular.

### Releasing to the PowerShell Gallery

- **MOD-10** Publish from a staging folder that an allowlist of files and folders fills.
  `Publish-PSResource` MUST NOT be pointed at the repository root.
- **MOD-11** Before the upload, import the staged copy in a new process and compare what it exports
  with the manifest.
- **MOD-12** `ReleaseNotes` in the manifest covers the current release and points to `CHANGELOG.md`.
  Measure `ReleaseNotes` and `Description` against the Gallery's limits before the release.
- **MOD-13** Leave a URI key such as `IconUri` or `HelpInfoURI` out of the manifest until it has a
  value. An empty string MUST NOT be assigned to it, and the release rehearsal checks for one.
- **MOD-14** In a release script, only the publish step is guarded by `$PSCmdlet.ShouldProcess()`.
  Every other step runs with `-WhatIf:$false` or with `$WhatIfPreference` cleared, so that `-WhatIf`
  rehearses the whole release.
- **MOD-15** A published module includes a license file, and the manifest's `LicenseUri` points to
  it.

### Module data and state

- **MOD-20** Static data and default configuration live in `.psd1` files under `Data`. The root
  module loads them into a `$script:` variable when the module is imported.
- **MOD-21** Cache a result that is expensive to get in a module-scope `$script:` variable, with an
  expiry time for each entry.
- **MOD-22** A module that holds module variables or other resources registers an `OnRemove` handler
  that cleans them up when the module is removed.

## Notes and examples

### Layout (MOD-01)

```text
ModuleName/
    ModuleName.psd1
    ModuleName.psm1
    Classes/            optional
    Private/
        Get-InternalThing.ps1
    Public/
        Get-Thing.ps1
    Data/               optional: static data and configuration (MOD-20)
        DefaultConfiguration.psd1
        ErrorCodes.psd1
    Tests/
        Unit/
            Get-Thing.Tests.ps1
        Integration/
        Performance/
    docs/               PlatyPS Markdown, the source of command help (PLT-02)
        ModuleName/
    en-US/              compiled help, packaged with the module
    Documentation/      optional: project documentation
    Configuration/      optional: environment configurations
    Scripts/            optional: utility scripts
    README.md
```

Every PowerShell project follows this structure. Add other folders only when the module has
something to put in them. A flat `Tests` folder, with the test files directly in it, is equally
valid; the tags of TST-04 then tell the test types apart.

### Manifest (MOD-02, MOD-03, MOD-04)

A `.psd1` file is data. PowerShell does not evaluate expressions in it, so `'$(New-Guid)'` stays the
literal text `$(New-Guid)` and the manifest is rejected. Generate the value once and paste it in.

```powershell
@{
    RootModule = 'ModuleName.psm1'
    ModuleVersion = '1.0.0'
    GUID = '00000000-0000-0000-0000-000000000000'
    Author = 'Name supplied by the user'
    CompanyName = 'Organization supplied by the user'
    Copyright = '(c) 2026 Organization supplied by the user. All rights reserved.'
    Description = 'One sentence that says what the module does.'

    PowerShellVersion = '7.6'
    CompatiblePSEditions = @('Core')

    FunctionsToExport = @('Get-Thing', 'Set-Thing')
    CmdletsToExport = @()
    VariablesToExport = @()
    AliasesToExport = @()

    PrivateData = @{
        PSData = @{
            Tags = @('Example')
            ProjectUri = 'https://github.com/owner/repository'
            LicenseUri = 'https://github.com/owner/repository/blob/main/LICENSE'
            RequireLicenseAcceptance = $false
        }
    }
}
```

The GUID above is a placeholder. Run `New-Guid` once and paste its output: every module needs its own
GUID, and it never changes afterwards. Set `Author`, `CompanyName`, `Copyright`, the URIs, and
`Tags` from what the user or the repository provides; do not invent them. Write the copyright year
as a literal: `'(c) $(Get-Date -Format yyyy) ...'` stays that literal text too.

When the project has `.github/powershell-attribution.md` (DOC-18), `Author` is its `Author` line,
`CompanyName` its `Company` line, and the holder in `Copyright` its `Copyright holder` line. Leave
out `CompanyName` when that line is empty, and name the author as the holder when the
`Copyright holder` line is empty.

Leave out `HelpInfoURI` unless the project publishes updatable help at that address: `Update-Help`
reports an error against a `HelpInfoURI` that has no `HelpInfo.xml` behind it. Shipping compiled
help in `en-US/` does not need the key. Leave out `IconUri` when there is no icon (MOD-13).

### Root module (MOD-05, MOD-08)

<!-- include: powershell-standards/Examples/Module-Structure-Example/ModuleExample.psm1 -->

This is the root module of a small working module in the standards repository, which also has an
explicit `FunctionsToExport`, a class used as a named output type, and private helpers that are
never exported. Match its shape instead of inventing one.

Without the `try` and `throw`, a function file that fails to load would produce an error message and
the import would continue, leaving the module loaded with commands missing.

Classes load first because a function file that uses a class as a parameter type needs the type to
exist when the file is read. When the function file is read first, the import still succeeds and the
function fails with `TypeNotFound` each time it is called. For the same reason such a file cannot be
dot-sourced on its own in a test; import the module instead. A cast or a `::new()` call in a
function body is resolved at run time, so it works whichever file loads first. A function that only
names a class in `[OutputType()]` writes the name as a string.

**MOD-08.** The `#Requires` line is the first line of the root module:

```powershell
#Requires -Version 7.6
```

Use `5.1` only when the module is built for Windows PowerShell. Tested: Windows PowerShell 5.1
refuses a root module that requires 7.6, with the error `ScriptRequiresUnmatchedPSVersion`.

The loader can report each file it loads with `Write-Verbose`. Tested on PowerShell 7.6 and Windows
PowerShell 5.1: `Import-Module -Verbose` does not show these lines; they appear when
`$VerbosePreference` is `'Continue'` in the session.

The root module does not set `$ErrorActionPreference`; see ERR-02 in
`.github/instructions/powershell-error-handling.instructions.md`.

### Testing private functions (MOD-07)

```powershell
InModuleScope ModuleName {
    Get-InternalThing -Name 'alpha' | Should-Be 'ALPHA'
}
```

### Releasing to the PowerShell Gallery (MOD-10 to MOD-15)

A Gallery version is in use from the moment it uploads. Its owner can unlist it but cannot delete
it, and the `.nupkg` stays downloadable at its direct URL afterwards: on 2026-11-19 four unlisted
versions each downloaded from that address. Only the Gallery's administrators delete a package, on
request, for a reason such as sensitive data in it. Each rule here answers a release that passed
every local check and then shipped the wrong content or failed at the upload.

**MOD-10, MOD-11.** When the repository is the module root, publishing that folder packs the working
tree. Measured with Microsoft.PowerShell.PSResourceGet 1.2.0 and 1.3.1: the package contains `.git`, the tests,
and the build scripts. Measured on one module: 313 files and 975 KB, all 213 files of `.git` among
them, against 46 files and 507 KB for the module itself. A staging folder ships only what the
allowlist names:

```powershell
$shipFiles = 'ModuleName.psd1', 'ModuleName.psm1', 'README.md', 'CHANGELOG.md', 'LICENSE'
$shipFolders = 'Classes', 'Private', 'Public', 'en-US'

$repositoryRoot = Split-Path -Path $PSScriptRoot -Parent
$outputRoot = Join-Path -Path $repositoryRoot -ChildPath 'out'
$stagePath = Join-Path -Path $outputRoot -ChildPath 'ModuleName'
if (Test-Path -LiteralPath $stagePath) {
    Remove-Item -LiteralPath $stagePath -Recurse -Force -WhatIf:$false
}
$null = New-Item -Path $stagePath -ItemType Directory -Force -WhatIf:$false

foreach ($item in $shipFiles + $shipFolders) {
    $sourcePath = Join-Path -Path $repositoryRoot -ChildPath $item
    Copy-Item -LiteralPath $sourcePath -Destination $stagePath -Recurse -WhatIf:$false
}

# A new process proves that the staged copy imports by itself. The path is an argument of the
# script block, so it is never part of the command text (SEC-10).
$manifestPath = Join-Path -Path $stagePath -ChildPath 'ModuleName.psd1'
$exported = @(& pwsh -NoProfile -Command {
        (Import-Module -Name $args[0] -PassThru -ErrorAction Stop).ExportedFunctions.Keys
    } -args $manifestPath)
if ($LASTEXITCODE -ne 0) {
    throw "The staged module failed to import. Exit code $LASTEXITCODE."
}

$expected = @((Import-PowerShellDataFile -LiteralPath $manifestPath).FunctionsToExport)
if (Compare-Object -ReferenceObject $expected -DifferenceObject $exported) {
    throw 'The staged module does not export what its manifest lists.'
}

if ($PSCmdlet.ShouldProcess($stagePath, 'Publish to the PowerShell Gallery')) {
    Publish-PSResource -Path $stagePath -Repository PSGallery -ApiKey $env:PSGALLERY_API_KEY
}
```

The script declares `[CmdletBinding(SupportsShouldProcess)]`, keeps `out/` in `.gitignore`, and takes
the API key from an environment variable that the CI secret store fills (CIC-06).

`-args` belongs to the script block form of `-Command`. Given the command as a string, `pwsh` joins
the arguments that follow to it, and the child ends with a parse error and exit code 1 for every
module, so the check blames a module that is sound. Run with PowerShell 7.6.11, PowerShell 7.7.1,
and Windows PowerShell 5.1 as the caller, on a module under a folder whose name holds a space and
under one whose name holds an apostrophe: the script block form ended with exit code 0 and
returned the exported names, as strings, and they matched the manifest. For a root module that
throws and for a manifest that does not exist it ended with exit code 1 and returned nothing.

**MOD-12.** Two manifest fields have limits that are enforced only at upload, so every local check
passes until the publish step is refused.

| Field | Limit |
| --- | --- |
| `ReleaseNotes` | 10,600 characters |
| `Description` | 4,000 characters |

The Gallery states the first limit when it refuses an upload:
`A package's ReleaseNotes property extracted from the PowerShell manifest may not be more than 10600 characters long.`
Two modules built to these standards were refused with it, each after every other check had passed
and the tag had been pushed. Their release notes had 11,190 and 12,523 characters with LF line
endings, and 11,319 and 12,699 with CRLF. `ReleaseNotes` grows that far when every release adds a
paragraph and none removes one. The limit is the Gallery's to change: in April 2023 the same
refusal named 10,000 characters.

The description limit was not met in a release. Both limits agree with the Gallery's feed as it was
on 2026-11-19. Of 776,860 package versions, none published after January 2016 has release notes of
more than 10,600 characters, and one has exactly 10,600. No description is longer than 4,000
characters when a line break is counted as one character, and one has exactly 4,000. Measure both
fields in the release script and in a test:

```powershell
$manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
$measurements = @(
    # The index reads a key that the manifest lacks as $null. Member access is a strict mode error.
    @{ Field = 'Description'; Text = $manifest['Description']; Limit = 4000 }
    @{ Field = 'ReleaseNotes'; Text = $manifest.PrivateData.PSData['ReleaseNotes']; Limit = 10600 }
)
foreach ($measurement in $measurements) {
    # A line break is counted as two characters, the larger of the two possible counts.
    $length = ([string]$measurement.Text).Replace("`r`n", "`n").Replace("`n", "`r`n").Length
    if ($length -gt $measurement.Limit) {
        $problem = "The manifest's $($measurement.Field) is $length characters."
        throw "$problem The PowerShell Gallery accepts at most $($measurement.Limit)."
    }
}
```

The count depends on the line endings, and which text the Gallery counts was not determined.
PSResourceGet writes the release notes into the `.nuspec` of the package with the line endings of
the system that publishes, CRLF on Windows and LF on Linux and macOS, whatever the manifest has.
The manifest in the package keeps its own. Measured with PSResourceGet 1.2.1 and 1.3.1 on Windows,
1.2.1 on Linux, and 1.2.0 on macOS.

Tags need no measurement. Those versions of PSResourceGet write the manifest's `Tags` and
`PSModule` into the package, and nothing for the commands. The rest of the list that
`Find-PSResource` shows is added by the Gallery: `PSEdition_<edition>` for each compatible edition,
`PSIncludes_Function`, and `PSFunction_<name>` and `PSCommand_<name>` for every exported function.
A module that exports cmdlets or DSC resources gains further tags of the same kind. That list is
not limited to 4,000 characters: a module with 100 functions, for which it has 6,709, was accepted,
and on 2026-11-19 the Gallery served a list of 9,031 characters for a package whose own tags have
92. A limit on the manifest's own `Tags` was not found either: no version published since 2025 has
more than 2,500 characters of them.

**MOD-13.** `IconUri = ''` is not "no icon". Measured with PSResourceGet 1.2.0 and 1.3.1, the pack fails with
`IconUrl cannot be empty`, and the message names neither the manifest nor the key. `ProjectUri = ''`
and `LicenseUri = ''` fail the same way. Have the rehearsal check for an empty URI key:

```powershell
$manifest = Import-PowerShellDataFile -LiteralPath $manifestPath
$psData = $manifest.PrivateData.PSData
$emptyKeys = @(
    foreach ($key in 'IconUri', 'ProjectUri', 'LicenseUri') {
        if ($psData.ContainsKey($key) -and [string]::IsNullOrWhiteSpace($psData[$key])) {
            $key
        }
    }
    if ($manifest.ContainsKey('HelpInfoURI') -and [string]::IsNullOrWhiteSpace($manifest['HelpInfoURI'])) {
        'HelpInfoURI'
    }
)
if ($emptyKeys.Count -gt 0) {
    throw "The manifest sets these URI keys to an empty value: $($emptyKeys -join ', ')."
}
```

Setting `IconUri` has no visible effect on the Gallery in any case: the package page renders the
Gallery's default icon and does not refer to the address in the key. That was the state of the
pages of two modules that set the key, on 2026-11-19.

**MOD-14.** `-WhatIf` sets `$WhatIfPreference`, and every cmdlet and script that the release script
calls inherits it (FUN-33). Unless the other steps are pinned, a rehearsal copies nothing and builds
nothing, and then either fails on the empty folder or passes having checked nothing. A script that
does not declare `SupportsShouldProcess` has no `-WhatIf` parameter to pin, so clear the preference
around the call:

```powershell
$savedWhatIf = $WhatIfPreference
$WhatIfPreference = $false
try {
    & (Join-Path -Path $PSScriptRoot -ChildPath 'Build-Help.ps1')
} finally {
    $WhatIfPreference = $savedWhatIf
}
```

Rehearse from a clean checkout, and test `-WhatIf` together with the script's other switches. A
folder left by an earlier run hides a step that now produces nothing.

Run the release from a version tag. The workflow runs every check again, refuses a tag that differs
from the manifest's `ModuleVersion`, stages, verifies, and publishes (CIC-08, CIC-10). When the
upload fails for a reason the rehearsal did not measure, nothing has been consumed: fix the
manifest, move the tag to the new merge commit, and release under the same number. Both modules
that were refused for their release notes went out that way, under the number of the refused
upload.

### Module data and state (MOD-20 to MOD-22)

The fragments below omit comment-based help to stay short. A real function carries it.

**MOD-20, MOD-22.** Load the data after the function files, and register the cleanup last:

```powershell
$dataPath = Join-Path -Path $PSScriptRoot -ChildPath 'Data/DefaultConfiguration.psd1'
$script:moduleConfiguration = Import-PowerShellDataFile -LiteralPath $dataPath -ErrorAction Stop

$ExecutionContext.SessionState.Module.OnRemove = {
    Remove-Variable -Name 'moduleConfiguration' -Scope Script -ErrorAction SilentlyContinue
}
```

`-ErrorAction Stop` makes a missing data file fail the import, as MOD-05 requires of every file.
`Remove-Module` runs the handler inside the module, where the `$script:` variables are still
visible.

**MOD-21.** Keep the cache in one `$script:` dictionary, and store each value with the time it
expires. The dictionary compares its keys ordinally (STY-24): in a `@{}` on Windows PowerShell
5.1, a key that only looks like another one receives the result that was cached for the other.

```powershell
$script:moduleCache = [System.Collections.Generic.Dictionary[string, hashtable]]::new(
    [System.StringComparer]::Ordinal)


function Get-CachedResult {
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [string]$Key,

        [Parameter(Mandatory)]
        [scriptblock]$Operation,

        [int]$ExpirationMinutes = 15
    )

    if ($script:moduleCache.ContainsKey($Key)) {
        $cacheEntry = $script:moduleCache[$Key]
        if ($cacheEntry.ExpirationTime -gt (Get-Date)) {
            return $cacheEntry.Value
        }
    }

    $result = & $Operation
    $script:moduleCache[$Key] = @{
        Value = $result
        ExpirationTime = (Get-Date).AddMinutes($ExpirationMinutes)
    }
    $result
}
```
