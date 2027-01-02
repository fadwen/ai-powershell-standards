# PowerShell module help with PlatyPS

These rules apply to the help Markdown under a module's `docs` folder and to the scripts that build
it. A module that exports commands writes their help as Markdown, and ships it compiled as external
help (MAML) that `Get-Help` reads. Functions that are not exported, and standalone scripts, use
comment-based help instead. See `.github/instructions/powershell-help.instructions.md`.

## Rules

- **PLT-01** Use Microsoft.PowerShell.PlatyPS 1.0.4 or later. You MUST NOT use the retired `platyPS`
  module or its commands (`New-MarkdownHelp`, `Update-MarkdownHelp`, `New-ExternalHelp`,
  `Get-HelpPreview`).
- **PLT-02** The Markdown under `docs/<ModuleName>/` is the source of help for exported commands.
  The compiled `en-US/<ModuleName>-Help.xml` is build output, and you MUST NOT edit it by hand.
- **PLT-03** PlatyPS generates the syntax blocks and the parameter metadata in the Markdown. To
  change them, change the function. Then run `Update-MarkdownCommandHelp`. You MUST NOT edit the
  blocks or the metadata by hand.
- **PLT-04** Every exported function has `.EXTERNALHELP <ModuleName>-Help.xml` inside its
  `<# ... #>` block. Add the keyword only after you generated the Markdown for the first time from
  the comment-based help of the function.
- **PLT-05** In the Markdown, put the command of each example in a fenced `powershell` code block.
  Write the explanation after the block, as ordinary text.
- **PLT-06** Committed Markdown MUST NOT contain a placeholder in double braces, such as
  `{{ Fill in the Description }}`. The content follows the same rules as comment-based help: it
  describes what the code does and invents nothing.
- **PLT-07** A related link is either a bare topic name, written `[Get-Thing]()`, or an absolute
  `https://` URL. The link MUST NOT be a relative path. When the target is a topic that `Get-Help`
  can resolve by itself, use the bare name. Examples are a command of the same module and an
  `about_` topic. For each other target, use a URL.
- **PLT-08** When you generate Markdown, pass `-Locale` explicitly.
- **PLT-09** CI fails in each of these cases:

  - The documented commands differ from the exported commands.
  - The documented parameters of a command differ from its real parameters.
  - `Test-MarkdownCommandHelp` reports a problem.
  - The project commits `en-US/`, and the committed help file differs from a build of the Markdown.
- **PLT-10** Every module generates its command help with Microsoft.PowerShell.PlatyPS and ships
  the compiled help in its package.
- **PLT-11** Give each command at least three examples that progress from simple to advanced. Give
  each example a description and the output to expect.
- **PLT-12** The help build SHOULD be part of the normal local build, so that a working tree always
  has current help.
- **PLT-13** A module with more than a handful of commands SHOULD have an `about_` topic for the
  concepts that belong to no single command.
- **PLT-14** Before a release, read the help of the packaged module with `Get-Help <Command> -Full`.
  Do this on a case-sensitive file system, not only on Windows.

## Notes and examples

### Use the supported module (PLT-01)

```powershell
Install-PSResource -Name Microsoft.PowerShell.PlatyPS -TrustRepository
```

The two modules have different command names and a different Markdown schema:

| Retired `platyPS` 0.14 | Microsoft.PowerShell.PlatyPS 1.x |
| --- | --- |
| `New-MarkdownHelp` | `New-MarkdownCommandHelp` |
| `Update-MarkdownHelp` | `Update-MarkdownCommandHelp` |
| `New-ExternalHelp` | `Export-MamlCommandHelp` |
| `New-ExternalHelpCab` | `New-HelpCabinetFile` |
| `Get-HelpPreview` | `Show-HelpPreview` |
| `Update-MarkdownHelpModule` | `Update-MarkdownModuleFile` |

`Update-MarkdownCommandHelp` reads Markdown written by the old module and rewrites it in the current
schema, so an existing project does not start its documentation again.

### How the pieces fit (PLT-02)

```text
Public/Get-Thing.ps1            the function, with .EXTERNALHELP and a one-line .SYNOPSIS
        |  New-MarkdownCommandHelp      once, at first generation
        |  Update-MarkdownCommandHelp   whenever the signature changes
        v
docs/ModuleName/Get-Thing.md    source: edit here, commit
docs/ModuleName/ModuleName.md   module page, commit
        |  Export-MamlCommandHelp       build step
        v
en-US/ModuleName-Help.xml       build output: what Get-Help reads
```

### The `.EXTERNALHELP` keyword (PLT-04)

Comment-based help takes precedence over a compiled help file. Without the keyword, `Get-Help` shows
the comment block and ignores the compiled file. With it, `Get-Help` reads the compiled file and
ignores the rest of the comment block.

```powershell
function Get-Thing {
    <#
    .EXTERNALHELP ModuleName-Help.xml
    .SYNOPSIS
    Gets things from the inventory service.
    #>
    [CmdletBinding()]
    [OutputType('Contoso.Thing')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [string[]]$Name
    )
}
```

Order matters for a new exported function, because `New-MarkdownCommandHelp` takes its text from
`Get-Help`, and the keyword hides the comment block from `Get-Help`:

1. Write full comment-based help in the function.
2. Run `New-MarkdownCommandHelp`. It copies the text into the Markdown.
3. Add `.EXTERNALHELP`. Then reduce the block to a one-line `.SYNOPSIS`.

In the wrong order, the build passes, but the generated Markdown contains only placeholders.

These details decide if `Get-Help` finds the compiled help:

- The value is a file name with no path, on the same line as the keyword.
- `Export-MamlCommandHelp` writes `<ModuleName>-Help.xml` with a capital `H`. Copy that exact name.
  On Linux and macOS, `Get-Help` does not find a file whose name has a different case, and every
  command loses its help. Windows hides the mistake, which is why PLT-14 asks for a check on a
  case-sensitive file system.
- Keep the keyword inside the `<# ... #>` block. When the keyword is a `#` line directly under an
  ordinary comment, `Get-Help` ignores it without any error.
- The keyword applies even when the compiled file does not exist yet. In a working tree without a
  build, `Get-Help` shows only the generated syntax. To read the help, preview it with
  `Show-HelpPreview -Path ./maml/ModuleName/ModuleName-Help.xml`, or build first. When the help
  build is part of the local build, each local build also writes the compiled file (PLT-12).

A `# .EXTERNALHELP` line outside the block can work too, but one arrangement of it fails with no
error and no warning. This was measured on PowerShell 7.6 and Windows PowerShell 5.1. Each time, the
same compiled help was in `en-US/`, and a blank line was before each separate block:

| Arrangement | Compiled help used |
| --- | --- |
| `.EXTERNALHELP` inside the `<# #>` block with `.SYNOPSIS` | Yes |
| `# .EXTERNALHELP` alone, no other help block | Yes |
| `# .EXTERNALHELP` alone, then a separate `<# .SYNOPSIS #>` block | Yes |
| Ordinary comment, blank line, `# .EXTERNALHELP`, then a separate block | Yes |
| Ordinary comment, no blank line, `# .EXTERNALHELP`, then a separate block | No |

A helpful comment directly above the keyword produces the arrangement of the last row. `Get-Help`
then shows the synopsis of the block and never reads the compiled help. In the third and fourth
rows, `Get-Help` also ignores the keyword when no blank line is between the `#` line and the
separate block. To avoid the question, put the keyword inside the block (PLT-04).

### Generating the Markdown the first time (PLT-08)

```powershell
Import-Module -Name ./ModuleName.psd1 -Force

$newMarkdownParameters = @{
    ModuleInfo = Get-Module -Name ModuleName
    OutputFolder = './docs'
    WithModulePage = $true
    Locale = 'en-US'
}
New-MarkdownCommandHelp @newMarkdownParameters
```

Under strict mode, `New-MarkdownCommandHelp` and `Update-MarkdownCommandHelp` of PlatyPS 1.0.4 fail,
also for a command with complete help. The error is, for example,
`The property 'inputTypes' cannot be found on this object`. The first command then writes no file,
and the second changes none. A build script sets strict mode (ERR-01). In such a script, call the two
commands in a scope that disables it:

```powershell
& {
    Set-StrictMode -Off
    New-MarkdownCommandHelp @newMarkdownParameters
}
```

This was measured with Microsoft.PowerShell.PlatyPS 1.0.4 on PowerShell 7.7.1, PowerShell 7.6.11, and
Windows PowerShell 5.1. The other PlatyPS commands in the samples of this file worked under strict
mode.

Without `-Locale`, every file gets the culture of the computer that runs the command. The files then
disagree with the `en-US` folder that the help is compiled into.

The result is `./docs/ModuleName/` with one file for each exported command and a module page. The
files are templates. Replace every placeholder in double braces with real content (PLT-06). When a
section is optional, as `## ALIASES` is, you can remove the section instead.

From here on, the content rules of comment-based help apply to the Markdown (PLT-06):

- The description says what the command is for.
- The text of each parameter gives its validation rules and the meaning of the value.
- The examples progress from simple to advanced (PLT-11).

After you generate the files, check the `## INPUTS` and `## OUTPUTS` sections. Each type is a
level-three heading that has the full type name and nothing else. The description is text under the
heading. Text from comment-based help can get into the heading.

If you generated the Markdown without `-WithModulePage`, add the module page later, after you write
the synopses:

```powershell
Measure-PlatyPSMarkdown -Path ./docs/ModuleName/*.md |
    Where-Object Filetype -Match 'CommandHelp' |
    Import-MarkdownCommandHelp -Path { $_.FilePath } |
    New-MarkdownModuleFile -OutputFolder ./docs -Force
```

### Writing examples (PLT-05)

````markdown
### Example 1: Get one thing

```powershell
Get-Thing -Name 'alpha'
```

Gets the thing named alpha.
````

This is the form that Microsoft documents for the Markdown. Where the Markdown is published, this
form renders as code. Microsoft.PowerShell.PlatyPS 1.0.4 does not convert the block when it compiles
the help, so `Get-Help` shows the example with its fence lines as plain text. Keep the fences anyway
(PLT-05). Without them, PlatyPS compiles the command as a paragraph, with a stray control character
after it.

### Updating after the module changes (PLT-03)

```powershell
Import-Module -Name ./ModuleName.psd1 -Force

Measure-PlatyPSMarkdown -Path ./docs/ModuleName/*.md |
    Where-Object Filetype -Match 'CommandHelp' |
    Update-MarkdownCommandHelp -Path { $_.FilePath }

Measure-PlatyPSMarkdown -Path ./docs/ModuleName/*.md |
    Where-Object Filetype -Match 'CommandHelp' |
    Import-MarkdownCommandHelp -Path { $_.FilePath } |
    Update-MarkdownModuleFile -Path ./docs/ModuleName/ModuleName.md
```

`-Path { $_.FilePath }` is a script block that PowerShell evaluates for each pipeline item. Without
the braces, `-Path $_.FilePath` binds one value before the pipeline runs, and the call fails.

The update adds what it can read from the command, and keeps the existing text. In a script that sets
strict mode, call `Update-MarkdownCommandHelp` in a scope that disables it, as the section about the
first generation shows.

The update writes backup files next to the originals, with the extension `.bak`. Before you commit,
compare each file with its backup. Then remove the backups. While the backup of a file is still
there, the next update of that file fails and changes nothing. To write no backups, pass `-NoBackup`,
and for `Update-MarkdownModuleFile` also `-Force`. An older backup then does not stop the command.

The update cannot infer two things:

- Output types come from `[OutputType()]` on the function.
- The update shows wildcard support only when the parameter has `[SupportsWildcards()]`.

The update does not remove a parameter that the command no longer has. After a rename, the
Markdown has the old parameter and the new one. When a command loses `SupportsShouldProcess`, the
Markdown keeps `Confirm` and `WhatIf`. A second update changes nothing. Remove such a parameter with
PlatyPS, here for the command `Get-Thing`:

```powershell
$commonParameters = [System.Management.Automation.PSCmdlet]::CommonParameters
$actual = @((Get-Command -Name Get-Thing).Parameters.Keys |
        Where-Object { $commonParameters -notcontains $_ })

$help = Import-MarkdownCommandHelp -Path ./docs/ModuleName/Get-Thing.md
$stale = @($help.Parameters | Where-Object { $actual -notcontains $_.Name })
foreach ($parameter in $stale) {
    $null = $help.Parameters.Remove($parameter)
}
$null = $help | Export-MarkdownCommandHelp -OutputFolder ./docs -Force
```

The export writes `./docs/ModuleName/Get-Thing.md` again without the sections of those parameters,
and keeps the written text of the other sections. For a file with no such parameter, it wrote the
same bytes. `New-MarkdownCommandHelp -Force` also removes the parameter, but it replaces the written
text with placeholders. This was measured with Microsoft.PowerShell.PlatyPS 1.0.4 on PowerShell
7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1.

A command that you added since the last run has no Markdown to update. Run `New-MarkdownCommandHelp`
for it, or generate into the same folder again. Without `-Force`, `New-MarkdownCommandHelp` does not
change an existing file, and a warning names each file that the command skipped.

### Validating (PLT-06, PLT-07)

```powershell
Measure-PlatyPSMarkdown -Path ./docs/ModuleName/*.md |
    Where-Object Filetype -Match 'CommandHelp' |
    Test-MarkdownCommandHelp -Path { $_.FilePath } -DetailView

$unfilled = Select-String -Path ./docs/ModuleName/*.md -Pattern '\{\{[^}]*\}\}' -List
if ($unfilled) {
    $names = ($unfilled.Path | Split-Path -Leaf) -join ', '
    throw "Help templates still contain placeholders: $names"
}

$relativeLinks = Select-String -Path ./docs/ModuleName/*.md -Pattern '^\s*-?\s*\[.+\]\((?!https?://|\))'
if ($relativeLinks) {
    $places = ($relativeLinks | ForEach-Object { "$($_.Filename):$($_.LineNumber)" }) -join ', '
    throw "Relative links in help Markdown: $places"
}
```

`Test-MarkdownCommandHelp` returns `True` for a file whose related links are relative paths. But
when `Get-Help` reads the compiled help, it throws `The specified URI ... is not valid` and returns
nothing. The two valid forms of PLT-07 are not interchangeable:

| Target | Form |
| --- | --- |
| A topic that `Get-Help` can resolve by itself, such as a command in this module or an `about_` topic | `- [Get-Thing]()` |
| Any other target | `- [Title](https://example.com/page)` |

The pattern above allows empty parentheses so that the bare form passes.

Use the bare form for each topic that `Get-Help` can resolve by itself (PLT-07). This is most
important for a command of the same module. An absolute URL for such a command is the common
mistake. The URL passes the check, but `Get-Help -Full` then shows a GitHub URL where a command name
is easier to read. The link also stops working when the repository moves or becomes private.

A user who installed the module from the Gallery has no checkout of the repository. For that reason
too, a relative path would be useless, even if `Get-Help` accepted it.

### Building the compiled help

```powershell
Measure-PlatyPSMarkdown -Path ./docs/ModuleName/*.md |
    Where-Object Filetype -Match 'CommandHelp' |
    Import-MarkdownCommandHelp -Path { $_.FilePath } |
    Export-MamlCommandHelp -OutputFolder ./maml -Force

$cultureFolder = Join-Path -Path $moduleOutputPath -ChildPath 'en-US'
$null = New-Item -Path $cultureFolder -ItemType Directory -Force
Copy-Item -LiteralPath ./maml/ModuleName/ModuleName-Help.xml -Destination $cultureFolder -Force
```

`maml/` is a build intermediate. Add it to `.gitignore`. Each project decides if it commits
`en-US/`, or produces the folder only when it builds the package. When `en-US/` is committed, the
drift gate below is what keeps it current. When the module is localized, add a culture folder for
each language.

A session that has the module loaded keeps the help that it read. After a build, import the module
with `-Force` or start a new session, and then read the help with `Get-Help`. `Import-Module`
without `-Force` still showed the help of the earlier build. This was measured on PowerShell 7.7.1,
PowerShell 7.6.11, and Windows PowerShell 5.1.

`about_*.help.txt` files are plain text that a person writes by hand. They go in the same culture
folder. The topic that PLT-13 asks for covers what belongs to no single command, such as
authentication setup and configuration precedence.

### Markdown linting

Generated help does not pass a general markdownlint configuration. The syntax block has no language
label, and the module page writes the description on one line. Each update writes both again, so do
not correct the generated files. Exclude them from the linter:

```yaml
- name: Lint Markdown
  uses: DavidAnson/markdownlint-cli2-action@v25
  with:
    globs: |
      **/*.md
      !**/docs/*/*.md
    config: '.markdownlint.json'
```

When you pass globs on the command line, a `.markdownlintignore` file has no effect.

### The CI drift gate (PLT-09)

Stale compiled help is worse than no help. With `.EXTERNALHELP`, users always see the stale text,
and `Get-Help` does not fall back to anything correct. Thus CI fails when the committed Markdown no
longer agrees with the module (PLT-09). When the project commits `en-US/`, CI also fails when the
committed help file no longer agrees with the Markdown.

```powershell
#Requires -Modules @{ ModuleName = 'Microsoft.PowerShell.PlatyPS'; ModuleVersion = '1.0.4' }

Import-Module -Name ./ModuleName.psd1 -Force

$documented = @((Get-ChildItem -Path ./docs/ModuleName/*.md).BaseName | Where-Object { $_ -ne 'ModuleName' })
$exported = @((Get-Module -Name ModuleName).ExportedFunctions.Keys)

$missing = @($exported | Where-Object { $_ -notin $documented })
$orphaned = @($documented | Where-Object { $_ -notin $exported })

if ($missing.Count -gt 0) {
    throw "Exported commands with no help Markdown: $($missing -join ', ')"
}
if ($orphaned.Count -gt 0) {
    throw "Help Markdown for commands that are no longer exported: $($orphaned -join ', ')"
}
```

To catch a changed signature as well, compare the parameters in the committed Markdown with those of
the loaded command:

```powershell
$commonParameters = [System.Management.Automation.PSCmdlet]::CommonParameters

foreach ($commandName in $exported) {
    $committed = Import-MarkdownCommandHelp -Path "./docs/ModuleName/$commandName.md"
    $documented = @($committed.Parameters | ForEach-Object { $_.Name } | Sort-Object)
    $actual = @((Get-Command -Name $commandName).Parameters.Keys |
            Where-Object { $commonParameters -notcontains $_ } |
            Sort-Object)

    if (($documented -join ',') -ne ($actual -join ',')) {
        $lists = "Markdown: $($documented -join ', '). Command: $($actual -join ', ')."
        throw "The documented parameters of $commandName differ from its parameters. $lists"
    }
}
```

The check omits only the common parameters of the loaded command. PlatyPS writes `Confirm`, `WhatIf`,
and the paging parameters into the Markdown as parameters of their own, so both lists have them. The
check thus also fails when a command gains or loses `SupportsShouldProcess`. This was measured with
Microsoft.PowerShell.PlatyPS 1.0.4 on PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell
5.1.

The message names both lists, because the correction depends on which list has the extra parameter.
`Update-MarkdownCommandHelp` adds a parameter that only the command has. It does not remove a
parameter that only the Markdown has. "Updating after the module changes" shows how to remove one.

`Compare-CommandHelp` is not suitable for this check. It writes a line for every property that it
inspects, so it returns output even when the two sides are identical.

The two checks above read the Markdown and the module. They do not read `en-US/`. After a change to
the Markdown alone, both pass, and `Get-Help` still shows the text of the earlier build. When the
project commits `en-US/`, compare the committed file with a new build:

```powershell
$committedPath = Convert-Path -LiteralPath ./en-US/ModuleName-Help.xml
$temporaryName = [System.IO.Path]::GetRandomFileName()
$buildRoot = Join-Path -Path ([System.IO.Path]::GetTempPath()) -ChildPath $temporaryName

try {
    # The build is inside try, so that a build that fails leaves no folder behind (ERR-22).
    $null = Measure-PlatyPSMarkdown -Path ./docs/ModuleName/*.md |
        Where-Object Filetype -Match 'CommandHelp' |
        Import-MarkdownCommandHelp -Path { $_.FilePath } |
        Export-MamlCommandHelp -OutputFolder $buildRoot -Force

    $builtPath = Join-Path -Path $buildRoot -ChildPath 'ModuleName/ModuleName-Help.xml'
    # The build writes the line endings of the platform, and git can check the committed file out
    # with others (STY-34).
    $built = [System.IO.File]::ReadAllText($builtPath).Replace("`r`n", "`n")
    $committed = [System.IO.File]::ReadAllText($committedPath).Replace("`r`n", "`n")
} finally {
    if (Test-Path -LiteralPath $buildRoot) {
        Remove-Item -LiteralPath $buildRoot -Recurse -Force
    }
}

# An ordinal comparison fails for each difference. -cne takes some different texts as equal (STY-24).
if (-not [string]::Equals($built, $committed, [System.StringComparison]::Ordinal)) {
    throw 'The compiled help in en-US differs from a build of the Markdown. Build the help and commit it.'
}
```

This was measured with Microsoft.PowerShell.PlatyPS 1.0.4 on Windows, with PowerShell 7.7.1,
PowerShell 7.6.11, and Windows PowerShell 5.1:

- Two builds of the same Markdown gave the same bytes on each version, so the comparison does not
  fail by itself.
- The builds on PowerShell 7.6.11 and on PowerShell 7.7.1 were the same.
- The build on Windows PowerShell 5.1 had the attributes of some elements in another order. Run the
  comparison on the edition of PowerShell that built the committed file.
- The build had CRLF line endings, and the committed file had LF. Without the two `Replace()` calls,
  the comparison failed for a current file.
- After one new sentence in the description of a command, the comparison failed.
- A build that failed left no folder behind.

The comparison also ran on GitHub's hosted runners for Linux, macOS, and Windows, with PowerShell
7.6.11. The committed file was built on Windows. On Linux and macOS, the build had LF line endings.
On each of the three systems, the build was the committed file after the two `Replace()` calls, and
the comparison passed.

### Migrating documentation written with platyPS 0.14

1. Do not load both modules in one session. Start a new session for the migration.
2. Run `Update-MarkdownCommandHelp` over the existing files.
3. In each converted file, complete or remove the `## ALIASES` section.
4. Add `.EXTERNALHELP` to every exported function (PLT-04). Then reduce the comment block of the
   function to a one-line `.SYNOPSIS`.
5. Before you commit, compare every file with its backup. Then remove the backups.

### Comment-based help keywords and their Markdown headings

| Comment-based help | PlatyPS Markdown |
| --- | --- |
| `.SYNOPSIS` | `## SYNOPSIS` |
| `.DESCRIPTION` | `## DESCRIPTION` |
| `.PARAMETER Name` | `### -Name` under `## PARAMETERS` |
| `.EXAMPLE` | `### Example 1: <title>` under `## EXAMPLES` |
| `.INPUTS`, `.OUTPUTS` | `## INPUTS`, `## OUTPUTS` |
| `.NOTES` | `## NOTES` |
| `.LINK` | `## RELATED LINKS` |
