# Evidence for the PowerShell CI rules

This file has the measurements behind the notes in
`.github/instructions/powershell-cicd.instructions.md`. It contains no rules. Read it to check or
dispute a statement, or before you measure one again. No agent loads it automatically.

Each heading names the rule. "The sample" is the code under the same rule in that file.

## CIC-01

Measured on Windows with PSScriptAnalyzer 1.25.0 on PowerShell 7.6.11, PowerShell 7.7.1, and Windows
PowerShell 5.1. Each ran with strict mode off and with `Set-StrictMode -Version Latest`, under the
error preference `Continue`. The file under analysis has two braces that are not closed, and the
results were the same in each run:

| Severity list | Findings |
| --- | --- |
| `Error, Warning` after the `-Severity` parameter | 0, and no error |
| `Error, Warning` under the `Severity` key of a settings file or of a hashtable | 0, and no error |
| `Error, Warning` after the parameter, beside the settings file of the sample | 0, and no error |
| `ParseError, Error, Warning`, after the parameter or under the key | 2 |
| None: no filter, the `PSGallery` or `ScriptSecurity` preset, `-IncludeRule`, or `-ExcludeRule` | 2 |
| None: the settings file of the sample, which has no `Severity` key | 2 |

## CIC-02

The imports of Pester 6.0.0, 6.0.1, 6.1.0, and 6.2.0 were measured on Linux, macOS, and Windows with
PowerShell 7.4.0 to 7.4.7 and 7.4.22. Pester 6.3.0 was imported, and ran a test, on PowerShell 7.4.0
on Windows. Strict mode was not compared.

## CIC-23

The versions of the scanners and the operating systems are those of the note. trufflehog ran four
times on each of Linux, macOS, and Windows. Each time, it read 1,500 random values in the form of a
Stripe key and 1,500 in the form of a GitHub token:

- It left out 0 to 6 of the first and 1 to 6 of the second. It reported each of them with
  `filtered_unverified` among its `--results`.
- With `code`, `user`, or `hash` in the value, in any letter case, it reported none of 100 values.
- It reported each of 3,000 values in which no three letters stand together.
