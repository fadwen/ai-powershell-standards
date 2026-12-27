# Examples

This folder has working code that follows the PowerShell standards in this repository. A file in
`Documentation/Anti-Patterns/` breaks them on purpose. The function, the module, and the negative
example have Pester tests.

## Requirements

- PowerShell 7.6 or later.
- Windows, for `Basic-Function-Example.ps1`. It calls the CIM commands and queries computers over
  WinRM.
- Pester 6.3.0 or later, to run the tests.
- PSScriptAnalyzer 1.25.0 or later, for the tests of the negative example in
  `Test-QualityGates.Tests.ps1`.

## Contents

| Example | What it shows |
| --- | --- |
| [Basic-Function-Example.ps1](Basic-Function-Example.ps1) | One advanced function, `Get-BasicServerInfo`, with pipeline input, errors for each item, and a named output type. |
| [Testing-Examples/](Testing-Examples/) | The tests for `Get-BasicServerInfo`, with the CIM commands and the clock mocked. |
| [Module-Structure-Example/](Module-Structure-Example/) | A small working module. Its own [README](Module-Structure-Example/README.md) describes it. |
| [Configuration/DefaultConfiguration.psd1](Configuration/DefaultConfiguration.psd1) | A settings file that contains data only. |
| [Test-QualityGates.ps1](../../Documentation/Anti-Patterns/Test-QualityGates.ps1) | A negative example in `Documentation/Anti-Patterns/`. It breaks the standards on purpose and is not code to copy. |

## Usage

Run the commands in this section from this folder.

### The function example

```powershell
. ./Basic-Function-Example.ps1

Get-BasicServerInfo -ComputerName 'SERVER01'
'SERVER01', 'SERVER02' | Get-BasicServerInfo -IncludeServices
```

Replace the names with the names of computers that accept WinRM connections. The first command
returns one `Example.ServerInfo` object. The second command takes the names from the pipeline, and
gives the `RunningServices` property of each object a value. When the function cannot query a
computer, it writes a non-terminating error. It still processes the remaining computers.

| Rule | What to look at in the file |
| --- | --- |
| DOC-02 | The help block is the first thing in the function body. |
| FUN-10 | `[OutputType('Example.ServerInfo')]` names the type, and the object has the same name as `PSTypeName`. |
| FUN-21 | `ComputerName` is an array that the `process` block loops over. |
| FUN-31 | The function only reads, so it does not declare `SupportsShouldProcess`. |
| SEC-03 | `Credential` is a `PSCredential` with the `Credential()` attribute and an empty default. |
| SEC-11 | An anchored `ValidatePattern` rejects a bad computer name when PowerShell binds the parameter. |
| ERR-13, ERR-14 | The `catch` block wraps the failure in a new `ErrorRecord`, passes it to `$PSCmdlet.WriteError()`, and continues with the next computer. |
| ERR-22 | The function closes the CIM session in `finally`. |

### The settings file

```powershell
$settings = Import-PowerShellDataFile -LiteralPath ./Configuration/DefaultConfiguration.psd1
$settings['Environments']['Production']['TimeoutSeconds']
```

The sample reads the file into a hashtable, and returns `10`, the timeout of the Production
environment.

### The negative example

[Test-QualityGates.ps1](../../Documentation/Anti-Patterns/Test-QualityGates.ps1) exists so that the
quality gates have something to find. Its header lists each rule that it breaks, in two groups: the
ones that PSScriptAnalyzer reports, and the ones that PSScriptAnalyzer does not report.

```powershell
$negativeExample = '../../Documentation/Anti-Patterns/Test-QualityGates.ps1'
Invoke-ScriptAnalyzer -Path $negativeExample -Settings ../../PSScriptAnalyzerSettings.psd1
```

The command shows the first group. An analysis run that must pass must omit this file by name.

## Tests

```powershell
Invoke-Pester -Path ./Testing-Examples, ../../Documentation/Anti-Patterns/Test-QualityGates.Tests.ps1
```

The command runs the tests for the function example and for the negative example. The tests for the
negative example record what its functions do. They fail when a contributor adds a place where the
file breaks a rule, or removes one. The module example has its own tests. See its README.

## Related files

- [PSScriptAnalyzerSettings.psd1](../../PSScriptAnalyzerSettings.psd1): the analyzer settings that
  check the layout rules.
- [Templates/Powershell-Module](../../Templates/Powershell-Module/): a module to copy and rename.
- The rules that the examples follow:
  [powershell-functions](../../.github/instructions/powershell-functions.instructions.md),
  [powershell-error-handling](../../.github/instructions/powershell-error-handling.instructions.md),
  [powershell-help](../../.github/instructions/powershell-help.instructions.md), and
  [powershell-pester](../../.github/instructions/powershell-pester.instructions.md).
