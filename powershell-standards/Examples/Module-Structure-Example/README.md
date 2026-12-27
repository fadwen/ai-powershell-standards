# ModuleExample

This is a small working module. It shows the layout that the PowerShell standards in this repository
give a module. It is an example to read and to copy from. No real service is behind it. The statuses
that it returns come from a fixed table with the services Billing, Identity, and Reporting.

## Requirements

- PowerShell 7.6 or later, Core edition. The module calls no platform-specific commands.
- The module needs no other module.
- Pester 6.3.0 or later, to run the tests.
- Microsoft.PowerShell.PlatyPS 1.0.4 or later, to rebuild the help.

## Installation

The module is not published. Import it from this folder:

```powershell
Import-Module -Name ./ModuleExample.psd1 -Force
```

## Usage

```powershell
Get-ExampleData -ServiceName 'Billing'
```

The command gets the status of the Billing service in the Development environment. The result is an
`ExampleServiceResult` object with `ServiceName`, `Environment`, `Status`, and `CheckedAt`
properties.

```powershell
'Billing', 'Identity', 'Reporting' | Get-ExampleData -Environment 'Test'
```

The command takes the service names from the pipeline and queries the Test environment.

```powershell
Get-ExampleData -ServiceName 'Billing', 'Missing', 'Reporting'
```

The command returns the results for Billing and Reporting, and writes a non-terminating error for
Missing. To end the command at the first error instead, add `-ErrorAction Stop`.

For the help of each parameter, run `Get-Help Get-ExampleData -Full`. For the behavior that the
examples above use, run `Get-Help about_ModuleExample`.

## Layout

```text
Module-Structure-Example/
    ModuleExample.psd1                  manifest; names the one exported function
    ModuleExample.psm1                  root module; loads Classes, Private, Public in that order
    Classes/
        ExampleClass.ps1                the ExampleServiceResult class
    Private/
        Connect-ExampleService.ps1      not exported
        Get-ExampleServiceStatus.ps1    not exported
    Public/
        Get-ExampleData.ps1             the exported function
    Tests/
        ModuleExample.Tests.ps1
    docs/
        ModuleExample/
            Get-ExampleData.md          source of the help for Get-ExampleData
            ModuleExample.md            module page
    en-US/
        ModuleExample-Help.xml          compiled from docs; this is what Get-Help reads
        about_ModuleExample.help.txt    written by hand
```

## What the example shows

| Rule | File | What to look at |
| --- | --- | --- |
| MOD-02 | `ModuleExample.psd1` | `FunctionsToExport` names the one public function. The module loads the two functions in `Private`, but does not export them. |
| MOD-05 | `ModuleExample.psm1` | Strict mode, then `Classes`, `Private`, and `Public`. A file that fails to load fails the import. |
| FUN-10 | `Public/Get-ExampleData.ps1` | `[OutputType('ExampleServiceResult')]` names the class as a string. |
| FUN-21 | `Public/Get-ExampleData.ps1` | `ServiceName` is an array that the `process` block loops over, so the pipeline and an array argument behave the same way. |
| ERR-10 | `Private/Get-ExampleServiceStatus.ps1` | For an unknown service, the function makes an `ErrorRecord` with the ID `ServiceNotFound`, and passes it to `$PSCmdlet.ThrowTerminatingError()`. |
| ERR-13 | `Public/Get-ExampleData.ps1` | The `catch` block passes that error to `$PSCmdlet.WriteError()` and continues with the next name. |
| DOC-09 | `Public/Get-ExampleData.ps1` | The exported function has `.EXTERNALHELP` and a one-line synopsis. The private functions keep full comment-based help. |
| MOD-07 | `Tests/ModuleExample.Tests.ps1` | The tests reach the private functions and the class with `InModuleScope`. |
| TST-17 | `Tests/ModuleExample.Tests.ps1` | The partial-failure tests merge the error stream and count the error records. |
| TST-20 | `Tests/ModuleExample.Tests.ps1` | The only mock is `Get-Date`, the clock. |

The rules are in
[powershell-modules](../../../.github/instructions/powershell-modules.instructions.md),
[powershell-functions](../../../.github/instructions/powershell-functions.instructions.md),
[powershell-error-handling](../../../.github/instructions/powershell-error-handling.instructions.md),
[powershell-help](../../../.github/instructions/powershell-help.instructions.md), and
[powershell-pester](../../../.github/instructions/powershell-pester.instructions.md).

## Tests

Run the tests from this folder:

```powershell
Invoke-Pester -Path ./Tests
```

## Help

The help for `Get-ExampleData` is in `docs/ModuleExample/Get-ExampleData.md`. After you edit that
file, compile the help again from this folder:

```powershell
Measure-PlatyPSMarkdown -Path ./docs/ModuleExample/*.md |
    Where-Object Filetype -Match 'CommandHelp' |
    Import-MarkdownCommandHelp -Path { $_.FilePath } |
    Export-MamlCommandHelp -OutputFolder ./maml -Force

Copy-Item -LiteralPath ./maml/ModuleExample/ModuleExample-Help.xml -Destination ./en-US -Force
```

The `maml` folder is a build intermediate, and the `.gitignore` of the repository excludes it. The
rules for the Markdown are in
[powershell-platyps](../../../.github/instructions/powershell-platyps.instructions.md).

## License

MIT. See [LICENSE](../../../LICENSE).
