# ModuleName

This is a module to copy and rename. Its layout is the one that the PowerShell standards in this
repository require. Without changes, it exports one function, `Get-TemplateFunction`. That function
returns the settings that `Configuration/DefaultConfiguration.psd1` defines for an environment. The
function shows the form of a module. Replace it with your own function.

## Requirements

- PowerShell 7.6 or later, Core edition. The module calls no platform-specific commands.
- The module needs no other module.
- Pester 6.3.0 or later, to run the tests.

## Installation

The template is not published. To try it as it is, import it from this folder:

```powershell
Import-Module -Name ./ModuleName.psd1 -Force
```

To start a module from the template, do these steps:

1. Copy this folder and give the copy the name of your module.
2. Rename `ModuleName.psd1` and `ModuleName.psm1` to that name. Set `RootModule` in the manifest to
   the new name of the `.psm1` file.
3. In the manifest, replace `GUID` with the output of `New-Guid`, and set `Author` and `Description`.
4. Replace `ModuleName` in each place where it is the name of the module:
   - In the test files.
   - In the file name of `Tests/ModuleName.Tests.ps1`.
   - In the type name `ModuleName.EnvironmentSetting`.

   Do not change the parameter `-ModuleName` of `Mock` and `Should-Invoke`, or the key `ModuleName`
   of the `#Requires` lines. They belong to Pester and PowerShell.
5. Run the tests. They pass before you change a function.
6. Replace `Get-TemplateFunction` and `Import-TemplateSetting` with your own functions, one file for
   each function. Name each public function in `FunctionsToExport`.

## Usage

```powershell
Get-TemplateFunction -Name 'Production'
```

The command gets the settings of the Production environment. The result is a
`ModuleName.EnvironmentSetting` object with `Name`, `LogLevel`, `TimeoutSeconds`, and `RetryCount`
properties.

```powershell
'Development', 'Staging', 'Production' | Get-TemplateFunction
```

The command takes the names from the pipeline. The settings file does not define Staging. Thus the
command returns the settings of Development and Production, and writes a non-terminating error for
Staging.

For the parameter and the examples, run `Get-Help Get-TemplateFunction -Full`.

## Layout

```text
Powershell-Module/
    ModuleName.psd1                         manifest; names the one exported function
    ModuleName.psm1                         root module; loads Classes, Private, Public in that order
    Configuration/
        DefaultConfiguration.psd1           the settings that Get-TemplateFunction returns
    Private/
        Import-TemplateSetting.ps1          not exported; reads the settings file
    Public/
        Get-TemplateFunction.ps1            the exported function
    Tests/
        Get-TemplateFunction.Tests.ps1
        Import-TemplateSetting.Tests.ps1
        ModuleName.Tests.ps1                the manifest and the list of exported commands
```

The template has no `Classes` folder. The root module skips a folder that does not exist, so add
`Classes` when the module defines a class.

## What the template shows

| Rule | File | What to look at |
| --- | --- | --- |
| MOD-02 | `ModuleName.psd1` | `FunctionsToExport` names the one public function, and the other export lists are empty. |
| MOD-05 | `ModuleName.psm1` | Strict mode, then `Classes`, `Private`, and `Public`. A file that fails to load fails the import. |
| ERR-10 | `Public/Get-TemplateFunction.ps1` | The `begin` block ends the function with `$PSCmdlet.ThrowTerminatingError()` when the settings cannot be used. |
| ERR-13 | `Public/Get-TemplateFunction.ps1` | An environment that is not defined goes to `$PSCmdlet.WriteError()`, and the loop continues with the next name. |
| FUN-10 | `Public/Get-TemplateFunction.ps1` | `[OutputType('ModuleName.EnvironmentSetting')]` names the type, and the object has the same name as `PSTypeName`. |
| STY-31 | `Private/Import-TemplateSetting.ps1` | The function finds the settings file from `$PSScriptRoot`. |
| TST-21 | `Tests/Get-TemplateFunction.Tests.ps1` | The mock of `Import-PowerShellDataFile` names the module, because the module makes the call. |
| MOD-07 | `Tests/Import-TemplateSetting.Tests.ps1` | The tests reach the private function with `InModuleScope`. |

The rules are in
[powershell-modules](../../.github/instructions/powershell-modules.instructions.md),
[powershell-functions](../../.github/instructions/powershell-functions.instructions.md),
[powershell-error-handling](../../.github/instructions/powershell-error-handling.instructions.md),
[powershell-style](../../.github/instructions/powershell-style.instructions.md), and
[powershell-pester](../../.github/instructions/powershell-pester.instructions.md).

## Tests

Run the tests from this folder:

```powershell
Invoke-Pester -Path ./Tests
```

## Help

`Get-TemplateFunction` has full comment-based help. To ship the help of the exported commands as
compiled external help, follow
[powershell-platyps](../../.github/instructions/powershell-platyps.instructions.md). Add
`.EXTERNALHELP` to a function only after you generate its Markdown. The reason is that the keyword
hides the comment block that PlatyPS generates the Markdown from.

## License

MIT. See [LICENSE](../../LICENSE). A module that starts from the template states its own license
here.
