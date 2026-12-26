# PowerShell modules: layout, manifest, loading

These rules apply to `.psm1` and `.psd1` files and to the function files that a module loads.

## Rules

- **MOD-01** Give a module these parts:

  - A manifest, `ModuleName.psd1`.
  - A root module, `ModuleName.psm1`.
  - A `Public` folder for exported functions.
  - A `Private` folder for internal functions.

  Put each function in its own file, named after the function. Put the tests under `Tests`, either
  directly in that folder or in the folders `Unit`, `Integration`, and `Performance`.
- **MOD-02** The manifest names every exported function in `FunctionsToExport`. That key MUST NOT
  contain a wildcard. `CmdletsToExport`, `VariablesToExport`, and `AliasesToExport` are `@()` unless
  the module really exports such an item.
- **MOD-03** A manifest contains only literal values. `GUID` is a real GUID that you generate once
  with `New-Guid`. `ModuleVersion` follows semantic versioning. When the `Copyright holder` line of
  the attribution file (DOC-18) is empty, name the author as the holder.
- **MOD-04** `RequiredModules` lists only modules that the code calls. You MUST NOT add a dependency
  for a feature that the module does not use.
- **MOD-05** The root module sets strict mode, then dot-sources `Classes`, `Private`, and `Public` in
  that order, and fails the import when any file fails to load.
- **MOD-06** When a module is imported, it MUST NOT do more work than to load its files. Each of
  these is more work: a network call, a prompt, and a change to the session outside the module.
- **MOD-07** A module MUST NOT export a function only so that a test can reach it. Tests reach
  private functions with `InModuleScope`.
- **MOD-08** The root module starts with a `#Requires -Version` line that matches the manifest's
  `PowerShellVersion`.
- **MOD-09** The module name follows PowerShell naming conventions, and its noun is singular.

### Releasing to the PowerShell Gallery

- **MOD-10** Publish from a staging folder that an allowlist of files and folders fills. You MUST
  NOT pass the repository root to `Publish-PSResource`.
- **MOD-11** Before the upload, import the staged copy in a new process. Then compare what the copy
  exports with the manifest.
- **MOD-12** `ReleaseNotes` in the manifest covers the current release and points to `CHANGELOG.md`.
  Before the release, measure `ReleaseNotes` and `Description` against the Gallery's limits.
- **MOD-13** Until a URI key such as `IconUri` or `HelpInfoURI` has a value, omit it from the
  manifest. You MUST NOT assign an empty string to it. The release rehearsal checks for one.
- **MOD-14** In a release script, `$PSCmdlet.ShouldProcess()` guards the publish step only. Every
  other step runs with `-WhatIf:$false` or with `$WhatIfPreference` cleared, so that `-WhatIf`
  rehearses the whole release.
- **MOD-15** A published module includes a license file, and the manifest's `LicenseUri` points to
  it.

### Module data and state

- **MOD-20** Static data and default configuration live in `.psd1` files under `Data`. The root
  module loads them into a `$script:` variable when the module is imported.
- **MOD-21** When a result is expensive to get, cache it in a module-scope `$script:` variable. Give
  each entry an expiry time.
- **MOD-22** A module that has module variables or other resources registers an `OnRemove` handler
  that releases them when the module is removed.

## Notes and examples

The full measurements for MOD-10, MOD-11, MOD-12, and MOD-13 are in
`.github/instructions/powershell-evidence/powershell-modules.md`. Read that file to check or dispute
a statement. You do not need it to apply a rule.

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
valid. The tags of TST-04 then distinguish the test types.

### Manifest (MOD-02, MOD-03, MOD-04)

A `.psd1` file is data. PowerShell does not evaluate expressions in it, so `'$(New-Guid)'` stays the
literal text `$(New-Guid)`, and PowerShell rejects the manifest. Generate the value once, and paste
it into the manifest.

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

The GUID above is a placeholder. Run `New-Guid` once, and paste its output. Every module needs its
own GUID, which never changes afterwards. Set `Author`, `CompanyName`, `Copyright`, the URIs, and
`Tags` from what the user or the repository provides. Do not invent them. Write the copyright year
as a literal: `'(c) $(Get-Date -Format yyyy) ...'` stays that literal text too.

When the project has `.github/powershell-attribution.md` (DOC-18), take these values from it:

- `Author` is its `Author` line.
- `CompanyName` is its `Company` line. When that line is empty, omit the key.
- The holder in `Copyright` is its `Copyright holder` line. When that line is empty, the author is
  the holder (MOD-03).

Omit `HelpInfoURI` unless the project publishes updatable help at that address. `Update-Help`
reports an error for a `HelpInfoURI` that has no `HelpInfo.xml` behind it. Compiled help in `en-US/`
does not need the key. When there is no icon, omit `IconUri` (MOD-13).

### Root module (MOD-05, MOD-08)

<!-- include: powershell-standards/Examples/Module-Structure-Example/ModuleExample.psm1 -->

This is the root module of a small working module in the standards repository. That module also has
an explicit `FunctionsToExport`, a class as a named output type, and private helpers that are never
exported. Use its structure. Do not invent one.

Without the `try` and `throw`, a function file that fails to load would cause an error message, and
the import would continue. The module would then be loaded with commands missing.

Classes load first because a function file can use a class as a parameter type. The type must then
exist when PowerShell reads the file. When PowerShell reads the function file first, the import
still passes, but the function fails with `TypeNotFound` each time it is called. For the same
reason, a test cannot dot-source such a file on its own. Import the module instead.

PowerShell resolves a cast or a `::new()` call in a function body at run time, so it works whichever
file loads first. A function that only names a class in `[OutputType()]` writes the name as a string
(FUN-10).

**MOD-08.** The `#Requires` line is the first line of the root module:

```powershell
#Requires -Version 7.6
```

Use `5.1` only when the module is built for Windows PowerShell 5.1 (VER-02). In a measurement,
Windows PowerShell 5.1 refused a root module that requires 7.6, with the error
`ScriptRequiresUnmatchedPSVersion`.

The loader can report each file that it loads with `Write-Verbose`. In a measurement on PowerShell
7.6 and Windows PowerShell 5.1, `Import-Module -Verbose` did not show these lines. They appear when
`$VerbosePreference` is `'Continue'` in the session.

The root module does not set `$ErrorActionPreference`. See ERR-02 in
`.github/instructions/powershell-error-handling.instructions.md`.

### Testing private functions (MOD-07)

```powershell
InModuleScope ModuleName {
    Get-InternalThing -Name 'alpha' | Should-Be 'ALPHA'
}
```

### Releasing to the PowerShell Gallery (MOD-10 to MOD-15)

A Gallery version is in use from the moment it uploads. Its owner can unlist it but cannot delete
it, and the `.nupkg` stays downloadable at its direct URL afterwards. Only the Gallery's
administrators delete a package, on request, for a reason such as sensitive data in it. Each rule
here answers a release that passed every local check and then shipped the wrong content or failed at
the upload.

**MOD-10, MOD-11.** When the repository is the module root, do not publish that folder. The package
then contains the working tree, with `.git`, the tests, and the build scripts. A staging folder
ships only what the allowlist names:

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

`-args` belongs to the script block form of `-Command`. When the command is a string, `pwsh` joins
the arguments that follow to it. The child process then ends with a parse error and exit code 1 for
every module. The check thus reports an error for a correct module. The script block form also works
for a folder whose name contains a space or an apostrophe.

**MOD-12.** For two manifest fields, the Gallery has limits that it enforces only at the upload.
Every local check thus passes until the Gallery refuses the publish step.

| Field | Limit |
| --- | --- |
| `ReleaseNotes` | 10,600 characters |
| `Description` | 4,000 characters |

The Gallery states the first limit when it refuses an upload:
`A package's ReleaseNotes property extracted from the PowerShell manifest may not be more than 10600 characters long.`
It refused two modules that were built to these standards with that message. Each time, every other
check had passed, and the tag was already pushed. `ReleaseNotes` grows that far when every release
adds a paragraph and none removes one. The Gallery can change the limit: in April 2023, the same
refusal named 10,000 characters.

The description limit was not met in a release. Both limits agree with the Gallery's feed as it was
on 2026-11-19. Measure both fields in the release script and in a test:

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

The count depends on the line endings, and which text the Gallery counts was not determined. In the
`.nuspec` of the package, PSResourceGet writes the release notes with the line endings of the system
that publishes. The manifest in the package keeps its own line endings.

Tags need no measurement. No limit on the manifest's own `Tags` was found. The list that the Gallery
adds for the exported functions is not limited to 4,000 characters.

**MOD-13.** `IconUri = ''` is not "no icon". The pack fails with `IconUrl cannot be empty`, and the
message names neither the manifest nor the key. `ProjectUri = ''` and `LicenseUri = ''` fail the
same way. Have the rehearsal check for an empty URI key:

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

`IconUri` has no visible effect on the Gallery in any case. The package page shows the Gallery's
default icon and does not refer to the address in the key.

**MOD-14.** `-WhatIf` sets `$WhatIfPreference`, and every cmdlet and script that the release script
calls inherits it (FUN-33). Unless the other steps are protected from it, a rehearsal copies nothing
and builds nothing. It then fails on the empty folder, or it passes and has checked nothing. A
script that does not declare `SupportsShouldProcess` has no `-WhatIf` parameter. When you call such
a script, clear the preference around the call:

```powershell
$savedWhatIf = $WhatIfPreference
$WhatIfPreference = $false
try {
    & (Join-Path -Path $PSScriptRoot -ChildPath 'Build-Help.ps1')
} finally {
    $WhatIfPreference = $savedWhatIf
}
```

Rehearse from a clean checkout. Test `-WhatIf` together with the other switches of the script. A
folder that an earlier run left hides a step that now produces nothing.

Run the release from a version tag. The workflow does these steps (CIC-08, CIC-10):

- It runs every check again.
- It refuses a tag that differs from the manifest's `ModuleVersion`.
- It stages, checks, and publishes the package.

When the upload fails for a reason that the rehearsal did not measure, the version number is not
used. Correct the manifest, and move the tag to the new merge commit. Then release under the same
number.

### Module data and state (MOD-20 to MOD-22)

The samples below omit comment-based help to stay short. A real function has it.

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

**MOD-21.** Keep the cache in one `$script:` dictionary. Store each value with its expiry time. The
dictionary compares its keys ordinally (STY-24). In a `@{}` on Windows PowerShell 5.1, a key that
only looks like another one receives the result that was cached for the other.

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
