# PowerShell help and comments

These rules apply to every `.ps1` and `.psm1` file. They cover comment-based help and ordinary
comments. Help for the commands that a module exports comes from Markdown.
`.github/instructions/powershell-platyps.instructions.md` describes that process.

## Rules

### Comment-based help

- **DOC-01** Every function and every script has comment-based help with `.SYNOPSIS`, `.DESCRIPTION`,
  one `.PARAMETER` for each parameter, at least one `.EXAMPLE`, `.INPUTS`, and `.OUTPUTS`.
- **DOC-02** In a function, the help block is the first thing inside the function body, before
  `[CmdletBinding()]`.
- **DOC-03** In a script, the help block comes before the `param()` block. Put a blank line between
  the help block and a `#requires` line. In a script without a `param()` block, put two blank lines
  between the help block and a function that follows.
- **DOC-04** Write new help as a `<# ... #>` block. Help that uses consecutive `#` lines is equally
  valid. Do not convert it. Keep a blank line between such help and a comment above it.
- **DOC-05** Help MUST describe what the code does. It MUST NOT contain an invented performance
  figure, an invented compliance claim, or behavior that the code does not have. If you do not know
  a fact, omit it.
- **DOC-06** `.OUTPUTS` names the same type as `[OutputType()]`. `.INPUTS` names the type that a
  caller can pipe in, or says `None`.
- **DOC-07** Help MUST NOT contain a version number, a date, or a change history. Add an author name
  only when the user gives one or `.github/powershell-attribution.md` lists one (DOC-18).
- **DOC-08** Each `.EXAMPLE` starts with a command that runs as written. After it come a blank line
  and a sentence that says what the command does. An explanatory line before that blank line MUST
  start with `#`. It MUST NOT be the first line.
- **DOC-09** A function that a module exports and documents as external help has only
  `.EXTERNALHELP <ModuleName>-Help.xml` and a one-line `.SYNOPSIS`. Private functions and scripts
  keep full comment-based help.

### Help content

- **DOC-10** `.SYNOPSIS` is one line of at most 80 characters. It uses the approved verb of the
  command, and it states the primary action and its value. It avoids technical jargon unless the
  jargon is necessary. When a synopsis is too long, write a shorter sentence that still says what
  the command does. Do not truncate the synopsis. Move the detail that no longer fits to
  `.DESCRIPTION`.
- **DOC-11** Give `.DESCRIPTION` only the parts that apply, in this order:

  1. The core functionality: the primary purpose and the key features.
  2. The reason why the command exists.
  3. The common use cases.
  4. The dependencies: required modules, permissions, and system requirements.
  5. The performance considerations.
  6. The side effects: changes to the system or environment.
- **DOC-12** Each `.PARAMETER` SHOULD state these facts:

  - The data type and its constraints.
  - Whether the parameter is mandatory.
  - Its pipeline support (ByValue, ByPropertyName).
  - The validation rules.
  - Why the parameter exists and when to use it.
  - Sample values.
- **DOC-13** Full help SHOULD have at least three examples of increasing complexity:

  - Basic use.
  - An advanced scenario with several parameters.
  - Use in a pipeline with other commands.
- **DOC-14** After its blank line, an example SHOULD have these labeled lines:

  - `DESCRIPTION:` states the scenario.
  - `OUTPUT:` states the expected output or behavior.
  - `USE CASE:` states the use case.

  Add a `DURATION:` line only for a time that was measured.
- **DOC-15** `.NOTES` contains these parts:

  - Security considerations: permissions and data handling.
  - Performance characteristics.
  - Known limitations, with their workarounds.

  The author's name, blog, LinkedIn address, and other profiles are there only when the user gives
  them or the project's attribution file lists them (DOC-07, DOC-18).
- **DOC-16** List the references, with one `.LINK` keyword for each: related commands, the online
  documentation of the command, and Microsoft documentation.
- **DOC-17** When they were measured, help documents the typical execution time, the memory use, and
  the scalability. It states no performance figure that was not measured (DOC-05).
- **DOC-18** When the project has `.github/powershell-attribution.md`, its lines are the author
  details: the `AUTHOR:` lines of `.NOTES` in new help, and the manifest keys of MOD-03. Use each
  line for which the user, or else the file, gives a value, with its label, in the order of the
  file. Omit each other line. You MUST NOT take a value from another source. Do not change existing
  help only to add the details.

### Comments

- **DOC-20** A comment explains why the code is the way it is. It MUST NOT restate what the code
  does. Commented-out code MUST NOT stay in a file.
- **DOC-21** A comment MUST stay true when read on its own. A file MUST NOT refer to a conversation,
  a review, or an earlier version of the code.
- **DOC-22** Record a deliberate departure from a rule in a comment of this form:
  `# Exception to <rule ID>: <reason>`. Put the comment directly above the statement or at the end
  of its line. One comment names one rule, and the reason says why the rule does not fit there. The
  user decides an exception. You MUST NOT add such a comment to make a check pass or to settle a
  review finding. The comment MUST NOT name a security rule (SEC), because a security finding is
  always reported.
- **DOC-23** When you suppress a finding of PSScriptAnalyzer, give the `SuppressMessageAttribute` a
  `Justification`. The justification says why the rule does not apply at that place.

## Notes and examples

The function template in the core instructions shows where help goes and the keywords that DOC-01
requires. DOC-10 to DOC-17 describe the content of full help. For a command that a module exports
(DOC-09), the same content goes into its PlatyPS Markdown. PlatyPS generates the type, mandatory,
and pipeline entries of each parameter there. The samples below are shortened.

**DOC-02.** `Get-Help` finds a help block only in certain positions. They were measured on
PowerShell 7.6 and Windows PowerShell 5.1:

| Position of the help block | Found by `Get-Help` |
| --- | --- |
| First in the function body, before `[CmdletBinding()]` | Yes |
| Last in the function body | Yes |
| Immediately before the `function` keyword, at most one blank line between | Yes |
| Before the `function` keyword with two or more blank lines between | No |
| Between `[CmdletBinding()]` and `param()` | No |
| After `param()`, before the code | No |

A block that `Get-Help` does not find produces no error. `Get-Help` then shows only the generated
syntax.

**DOC-03.** When a `#requires` line is directly above the help block, `Get-Help` does not find the
help. This sample has the blank line that prevents that:

```powershell
#requires -Version 7.6

<#
.SYNOPSIS
Rotates the application log files.

.DESCRIPTION
Compresses log files older than the retention period and removes the originals.

.PARAMETER LogDirectory
Folder that contains the log files.

.EXAMPLE
./Invoke-LogRotation.ps1 -LogDirectory './logs'

Rotates the log files in the logs folder.

.INPUTS
None.

.OUTPUTS
None.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$LogDirectory
)
```

A help block directly above a function is the help of that function (DOC-02), also when it was
written for the script. This was measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows
PowerShell 5.1, with strict mode off and on:

- With one blank line between the help block and the function, `Get-Help` on the script shows the
  file name and no synopsis.
- With two blank lines, or with another statement between them, it shows the synopsis.
- `param()` counts as such a statement when `[CmdletBinding()]` is above it, or when a blank line is
  before or after it.

The two blank lines of STY-07 thus decide whose help the block is.

**DOC-04.** In help written with `#` lines, an ordinary comment directly above the first keyword
makes the whole block an ordinary comment. This sample has the blank line that prevents that:

```powershell
function Get-Example {
    # Looks up the example record.

    # .SYNOPSIS
    # Gets an example.
    [CmdletBinding()]
    param()
}
```

Without the blank line after the first comment, `Get-Help Get-Example` shows no synopsis.

**DOC-08.** `Get-Help` adds the prompt to the first line of an example, so do not type one. It shows
the text after the blank line as the description. PowerShell 7 shows every line before the blank
line as code. Windows PowerShell 5.1 shows only the first line as code, which is why the command
comes first.

```powershell
<#
.EXAMPLE
Get-ConfigValue -Path './settings.json' -Name 'Region'

Gets the Region value from settings.json.

.EXAMPLE
$values = 'Region', 'Tier' | Get-ConfigValue -Path './settings.json'
# $values[0].Name is 'Region'

Takes the names from the pipeline and keeps the results in a variable.
#>
```

**DOC-09.** `.EXTERNALHELP` makes `Get-Help` read the module's compiled help file and ignore the
rest of the comment block. Detail in that block is thus never shown. This sample has only the two
keywords of the rule:

```powershell
function Get-Widget {
    <#
    .EXTERNALHELP Contoso.Widgets-Help.xml
    .SYNOPSIS
    Gets widgets from the inventory service.
    #>
    [CmdletBinding()]
    [OutputType('Contoso.Widget')]
    param()
}
```

**DOC-12 to DOC-16.** This sample has the labeled layout, shortened to one parameter and one
example:

```powershell
<#
.PARAMETER ComputerName
[string[]] (Mandatory: Yes, Pipeline: ByValue, ByPropertyName)

Specifies one or more target computer names for data collection.

VALIDATION RULES:
- Must be valid computer names (NetBIOS or FQDN)
- Maximum 50 computers per execution

BUSINESS CONTEXT:
Used to target specific servers for monitoring. Group servers by function for meaningful reports.

EXAMPLES:
- Single server: 'SERVER01'
- Multiple servers: 'SERVER01', 'SERVER02', 'SERVER03'

.EXAMPLE
Get-ServerHealth -ComputerName 'SERVER01' -IncludePerformance

DESCRIPTION: Basic health check with performance metrics.
OUTPUT: Health status object with CPU, memory, and disk information.
USE CASE: Daily server health verification during morning checks.

.NOTES
SECURITY CONSIDERATIONS:
- Requires local administrator privileges on target servers.

KNOWN LIMITATIONS:
- Computers must be reachable through WinRM.

.LINK
Get-CimInstance

.LINK
Test-Connection
#>
```

On PowerShell 7.6 and Windows PowerShell 5.1, `Get-Help` kept these lines and the blank lines
between them. It listed each `.LINK` as one related link.

**DOC-18.** The attribution file is a list of labeled lines that the project completes:

```markdown
- Author: Alex Example
- Company:
- Copyright holder: Alex Example
- Blog: https://blog.example.com
- LinkedIn: https://www.linkedin.com/in/alex-example
```

New help then ends its `.NOTES` with each line for which the user, or else the file, gives a value.
`Company` is empty, so the sample omits it. `Copyright holder` belongs to the manifest only:

```powershell
<#
.NOTES
KNOWN LIMITATIONS:
- Computers must be reachable through WinRM.

AUTHOR:
- Author: Alex Example
- Blog: https://blog.example.com
- LinkedIn: https://www.linkedin.com/in/alex-example
#>
```

On PowerShell 7.6 and Windows PowerShell 5.1, `Get-Help -Full` showed the `AUTHOR:` block as
written, after the other notes.

The standards installer creates the file when it is missing and never changes it. When
the standards repository has a profile of the project's GitHub owner, the installer starts from that
profile. Otherwise, it starts from an empty template.

**DOC-20.**

```powershell
# Compliant: says why
# The service rejects requests for more than 100 items, so page through the results.
$pageSize = 100

# Non-compliant: restates the code
# Set page size to 100
$pageSize = 100
```

**DOC-22.** The comment keeps the decision with the code, where every agent and every reviewer reads
it. A note in a project file that only one tool loads does not do that.

```powershell
function Get-StaleRecord {
    [CmdletBinding()]
    [OutputType('Contoso.StaleRecord')]
    param()

    try {
        $session = Connect-RecordStore -ErrorAction Stop
    } catch {
        # Exception to ERR-11: the scheduled cleanup that calls this command sets no error
        # preference, and it must end when the store cannot be reached.
        Write-Error -ErrorRecord $_ -ErrorAction Stop
    }

    Get-RecordStoreItem -Session $session -Stale
}
```

The reason can have several comment lines. When a blank line separates the comment from the
statement, the comment excuses nothing.

A review lists a recorded exception with its reason, apart from the findings. It reports one whose
reason is missing or no longer true (DOC-21). The compliance check of the standards repository,
`Test-StandardsCompliance.ps1`, reports the excused finding with the severity Information and does
not fail on it. It reports the comment itself in these cases:

- The reason is missing.
- The comment is not in this form.
- The comment names a rule that the check covers, but the comment excuses nothing.

A security rule is not excused this way. Under `# Exception to SEC-01: test data`, a literal
password would pass the check. An agent with a failing check is tempted to add that comment. The
check thus keeps a security finding at its severity and reports the comment as well. An ordinary
comment can still say why the code is as it is (DOC-20).

The comment does not silence PSScriptAnalyzer. To suppress a finding of PSScriptAnalyzer, put a
`SuppressMessageAttribute` on the function, and give the attribute a justification (DOC-23):

```powershell
[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSAvoidUsingWriteHost', '', Justification = 'The menu needs color.')]
[CmdletBinding()]
param()
```

The justification keeps its reason when the line is too long (STY-09). A review reports an attribute
that has no justification. It also reports a justification whose reason is missing or no longer
true, as it does for an exception comment. The `powershell-review` and `powershell-security-review`
skills read the suppressions for that. `Invoke-ScriptAnalyzer -SuppressedOnly` lists them with their
justifications.
