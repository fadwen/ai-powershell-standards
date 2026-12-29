# PowerShell functions: structure, parameters, output

These rules apply to every function in a `.ps1` or `.psm1` file. The function template in the core
instructions shows them together.

## Rules

### Structure

- **FUN-01** Write every function as an advanced function, with `[CmdletBinding()]` and a `param()`
  block. A function MUST NOT use `$args`.
- **FUN-02** A function does one job and returns objects. Formatting (`Format-*`), `Out-*`, and
  `Write-Host` belong in the calling script, not in a reusable function.
- **FUN-03** Keep state between calls in `$script:` variables. Code MUST NOT create a `$global:`
  variable.
- **FUN-04** `return` in a `begin` block ends only that block. `process` and `end` still run. To
  stop the command there, call `$PSCmdlet.ThrowTerminatingError()`, or set a variable and check it
  at the top of `process`.
- **FUN-05** Code that runs in `Start-Job`, a runspace, or `ForEach-Object -Parallel` does not see
  the caller's variables, `$script:` state, or the module's private functions. Pass what the code
  needs with `-ArgumentList`, `$using:`, or a parameter. Keep a contract test that refuses a
  `$script:` read inside such a block.
- **FUN-06** Inside a nested function, `$PSBoundParameters` is that function's own. Before you
  define the nested function, capture what it needs from the outer one in a plain variable.
- **FUN-07** A script block that is made in one place and run later MUST read the values that it was
  made for. A script block keeps the name of a variable, not its value, so every one that a loop
  makes reads the last value. Close the script block over its variables with `.GetNewClosure()`. A
  closed script block no longer runs in its module. Thus, before you make the script block, capture
  a private function and `$script:` state in local variables. A script block for a job or a runspace
  takes its values as FUN-05 says.

### Output

- **FUN-10** Declare `[OutputType()]` with the type that the function returns. For a custom object
  or a class of the module, name the type as a string. On a custom object, also set `PSTypeName`.
  You MUST NOT use `[OutputType([PSCustomObject])]`.
- **FUN-11** Write each object to the pipeline as soon as it is ready. A function MUST NOT collect
  its results in a list and return the list at the end.
- **FUN-12** Write only intended output to the success stream. When you call a method or a command
  for its side effect, discard its return value with `$null = ...` or `[void](...)`.
- **FUN-13** An object that a function received as input belongs to the caller. The function MUST
  NOT add a member to it or change one of its properties. The exception is a command whose purpose
  is to change that object. Say so in the help of that command. To add a property, return a new
  object.

### Parameters

- **FUN-20** Give every parameter a type. Use `[switch]` for a flag, never `[bool]`. Never give a
  switch a default of `$true`.
- **FUN-21** A function MUST use a `process` block to handle a parameter that accepts pipeline
  input. Declare the parameter as an array. Loop over it in that block, so that pipeline input and a
  directly passed array behave the same way.
- **FUN-22** Validate input with attributes so that a bad value fails at binding: `ValidateSet`,
  `ValidateRange`, `ValidatePattern`, `ValidateScript`, `ValidateNotNullOrEmpty`. PowerShell does
  not validate a default value, so that value MUST itself be valid.
- **FUN-23** Do not add `[ValidateNotNullOrEmpty()]` to a mandatory `[string]` parameter. Mandatory
  binding already rejects `$null` and an empty string. Where a validation attribute fits, reject
  whitespace-only text with it. FUN-27 covers the check in the function body.
- **FUN-24** At most the first one or two parameters SHOULD be positional. When only some are
  positional, set `[CmdletBinding(PositionalBinding = $false)]`. Mark those parameters with
  `Position`.
- **FUN-25** A function that reduces its pipeline input to one result collects the input in
  `process` and returns the result in `end`. Piped input and an array argument then give the same
  answer.
- **FUN-26** Read data that came from an API or a file through one accessor that handles a
  dictionary and an object. Index syntax (`$data['key']`) reads only a dictionary, and member syntax
  (`$data.key`) can return a dictionary's own property instead of the data.
- **FUN-27** Before a function knows that a parameter has a value, it MUST NOT pass that value to
  another command. An optional `[string]` that the caller omitted is an empty string, and its
  validation attributes do not run. Before a critical operation, also check the value in the
  function body. When it is empty or whitespace, end with `$PSCmdlet.ThrowTerminatingError()`.
  Otherwise, pass on the trimmed value.
- **FUN-28** A parameter that takes a property name reads it as a wildcard pattern. You MUST NOT
  pass a property name that comes from data, such as a column header, to such a parameter:

  - `-Property` of `Select-Object`, `Sort-Object`, `Group-Object`, `Measure-Object`, `Where-Object`,
    `Compare-Object`, `ConvertTo-Html`, `Join-String`, and the `Format-` commands.
  - `-GroupBy` and `-ExcludeProperty` of the `Format-` commands.
  - `-ExcludeProperty` and `-ExpandProperty` of `Select-Object`.
  - `-MemberName` of `ForEach-Object`, and `-Name` of `Get-Member`.

  Read the value with `$object.PSObject.Properties[$name]`. Give the command a script block that
  reads it that way.

### State changes

- **FUN-30** A function that changes state MUST declare `SupportsShouldProcess` and guard every
  change with `$PSCmdlet.ShouldProcess()`. When the change is destructive, add
  `ConfirmImpact = 'High'`.
- **FUN-31** A read-only function, such as one with the verb `Get`, `Test`, or `Find`, MUST NOT
  declare `SupportsShouldProcess`.
- **FUN-32** A command that asks for confirmation beyond `ShouldProcess` MUST offer `-Force` for
  unattended use. The command MUST treat a session that cannot answer as a refusal. When the command
  compares the answer with a word, anything else, including no answer, is also a refusal.
- **FUN-33** `-WhatIf` sets `$WhatIfPreference` for every command and script that the function
  calls. Pass `-WhatIf:$false` to a call that must still run. Enumerate with a script block, not
  with `ForEach-Object -MemberName`, which returns nothing under `-WhatIf`.

## Notes and examples

The full measurements for FUN-07, FUN-13, and FUN-28 are in
`.github/instructions/powershell-evidence/powershell-functions.md`. Read that file to check or
dispute a statement. You do not need it to apply a rule.

The samples below omit comment-based help to stay short. A real function has it (DOC-01).

**FUN-04.** A `return` in `begin` that was meant to cancel the command lets `process` run for every
input object. Record the decision and act on it in `process`:

```powershell
begin {
    $targetExists = Test-Path -LiteralPath $LiteralPath
}

process {
    if (-not $targetExists) {
        return
    }

    foreach ($item in $Name) {
        Remove-ReportEntry -LiteralPath $LiteralPath -Name $item
    }
}
```

**FUN-05.** A job starts in a new process, and a runspace or parallel block starts without the
calling scope. A read of `$script:` state there returns `$null`. A call to a private function fails
only inside the worker, and a Pester mock does not reach the worker either. The caller sees no error
unless it checks the worker's output.

```powershell
$results = $computerNames | ForEach-Object -Parallel {
    Test-Connection -TargetName $_ -Count 1 -TimeoutSeconds $using:timeoutSeconds -Quiet
} -ThrottleLimit 8
```

Before you make code parallel, measure it. A module that keeps one session for each process can fail
under runspaces in ways that separate processes do not.

The contract test parses each source file and fails when a `$script:` variable appears inside the
script block of `Start-Job`, `Start-ThreadJob`, or `ForEach-Object -Parallel`.

**FUN-06.** This was measured on PowerShell 7.6 and Windows PowerShell 5.1. When a function that was
given `-Force` calls a nested function, the nested one finds no `Force` key in `$PSBoundParameters`.
But it does see a variable that the outer function assigned first.

**FUN-07.** Here a loop builds two calculated properties, for the columns `A` and `B` of a row:

```powershell
$properties = foreach ($name in 'A', 'B') {
    @{ Name = $name; Expression = { $_.$name }.GetNewClosure() }
}
$row | Select-Object -Property $properties
```

Without `.GetNewClosure()`, both properties read column `B`. With it, each one reads its own column.
A loop is the common case. The same is true for any variable that changes later.

The closure is bound to a new dynamic module of its own, with a copy of the variables of the scope
that made it. It does not run in the module of the function that made it. In a module, a closed
script block therefore has these limits:

- A call to a private function of the module raises a `CommandNotFoundException`. In a calculated
  property, the same call gives an empty value and no error.
- A `$script:` variable of the module is empty, also under strict mode.

Before you make the script block, capture both. `Get-Command` returns the private function while the
code still runs in the module, and `&` runs it from the closure:

```powershell
$formatCommand = Get-Command -Name Format-PrivateValue
$unit = $script:defaultUnit
$properties = foreach ($name in 'A', 'B') {
    @{ Name = $name; Expression = { & $formatCommand -Value $_.$name -Unit $unit }.GetNewClosure() }
}
```

`Format-PrivateValue` and `$script:defaultUnit` stand for the module's own. The copies are taken
when the script block is made: a later change to `$script:defaultUnit` does not reach it.

A closure does nothing for a script block that is passed to a job. With `Start-Job` in the loop, the
script block reads an empty `$name`, with and without `.GetNewClosure()`. `$using:name` gives each
value (FUN-05).

**FUN-10.** `PSTypeName` becomes the object's first type name. It is not a property of the object, so
read it with `$object.PSObject.TypeNames[0]`, not `$object.PSTypeName`.

```powershell
[CmdletBinding()]
[OutputType('Contoso.DiskReport')]
param()

[PSCustomObject]@{
    PSTypeName = 'Contoso.DiskReport'
    Name = $drive.Name
    FreeGigabytes = [math]::Round($drive.Free / 1GB, 1)
}
```

When the name of a class is a string, as in `[OutputType('DiskReport')]`, the function file parses
before the class is loaded.

**FUN-11, FUN-21.** Streaming keeps memory flat and lets the caller stop early. A caller that needs an
array wraps the call: `$reports = @(Get-DiskReport)`.

```powershell
function Get-FileHashSummary {
    [CmdletBinding()]
    [OutputType('Contoso.FileHashSummary')]
    param(
        [Parameter(Mandatory, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('FullName')]
        [string[]]$LiteralPath
    )

    process {
        foreach ($item in $LiteralPath) {
            $hash = Get-FileHash -LiteralPath $item -Algorithm SHA256 -ErrorAction Stop
            [PSCustomObject]@{
                PSTypeName = 'Contoso.FileHashSummary'
                Path = $hash.Path
                Hash = $hash.Hash
            }
        }
    }
}
```

Without the `process` block, a function that receives pipeline input runs once, with the last item
only.

**FUN-12.** Anything that a statement returns and that nothing captures becomes function output.
Common sources are `StringBuilder.Append()`, `HashSet.Add()`, `Dictionary.Remove()`, and `New-Item`.

```powershell
$null = $builder.AppendLine($line)
$null = New-Item -Path $reportDirectory -ItemType Directory -Force
```

**FUN-13.** `Add-Member` changes the object that it is given, and a function receives the caller's
object, not a copy. A function that adds a `Key` property to its input with `Add-Member` leaves that
property on the caller's object. A second call with the same object then writes the error
`MemberAlreadyExists`. A function that builds a new object leaves the caller's object as it was:

```powershell
process {
    foreach ($item in $InputObject) {
        $copy = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::OrdinalIgnoreCase)
        $copy['PSTypeName'] = 'Contoso.KeyedRecord'
        foreach ($property in $item.PSObject.Properties) {
            $copy[$property.Name] = $property.Value
        }
        $copy['Key'] = Get-RecordKey -InputObject $item

        [PSCustomObject]$copy
    }
}
```

The new object gets a type name of its own (FUN-10). It does not have the type name of the input.

The dictionary is created with a comparer because the property names are keys that come from the
input (STY-24). With `[ordered]@{}` in place of that dictionary, two names that only look the same
become one key on Windows PowerShell 5.1. The copy then has only the second property, and no error
appears. `OrdinalIgnoreCase` is correct for an object, which cannot have two properties whose names
differ by case alone.

The copy is of the top level only. When the `Tags` property of the input contains a `List[string]`,
the `Tags` of the copy is the same list. A function that adds to that list changes the caller's
object. Before you change such a value, copy it as well, as in
`$copy['Tags'] = [System.Collections.Generic.List[string]]::new([string[]]$item.Tags)`.

The loop is for an object. The `PSObject.Properties` of a dictionary are its own members, `Keys`,
`Values`, `Count`, and the rest, and not its entries (FUN-26). Copy a dictionary into a new
dictionary:

```powershell
$copy = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::Ordinal)
foreach ($entry in $item.GetEnumerator()) {
    $copy[$entry.Key] = $entry.Value
}
```

Give the copy the comparer of the source, because another comparer can lose a key of the source. The
exception is `Ordinal`, which loses none, whatever the source uses. That is why the sample has it. A
copy that code then reads by key needs the comparer of the source. For a
`Dictionary[string, object]`, that is its `Comparer` property. For `@{}`, it is `OrdinalIgnoreCase`
on PowerShell 7 (STY-24).

For an object, `$item | Select-Object -Property *, @{ Name = 'Key'; Expression = { ... } }` gave the
same properties and is the shorter form. Its result has the type name
`Selected.System.Management.Automation.PSCustomObject`. A command whose purpose is to change its
input, such as one with the verb `Set` or `Update`, says so in its help (FUN-13). FUN-30 also covers
such a command.

**FUN-23.** `[ValidateNotNullOrWhiteSpace()]` exists in PowerShell 7.6 but not in Windows
PowerShell 5.1.

```powershell
# PowerShell 7.6
[Parameter(Mandatory)]
[ValidateNotNullOrWhiteSpace()]
[string]$DisplayName

# Also valid on Windows PowerShell 5.1
[Parameter(Mandatory)]
[ValidateScript({ -not [string]::IsNullOrWhiteSpace($_) })]
[string]$DisplayName
```

**FUN-25.** A collection that is passed by parameter reaches `process` once, as one argument. A
piped collection is unrolled, and `process` runs once for each element. A function that folds its
input into one result therefore gives a different answer on each path unless it collects first. No
error appears either way, and every result has the declared type.

```powershell
function Get-SizeSummary {
    [CmdletBinding()]
    [OutputType('Contoso.SizeSummary')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [long[]]$Length
    )

    begin {
        $lengths = [System.Collections.Generic.List[long]]::new()
    }

    process {
        foreach ($item in $Length) {
            $lengths.Add($item)
        }
    }

    end {
        [PSCustomObject]@{
            PSTypeName = 'Contoso.SizeSummary'
            Count = $lengths.Count
            Total = ($lengths | Measure-Object -Sum).Sum
        }
    }
}
```

Without the `end` block, `10, 20, 30 | Get-SizeSummary` returns three summaries of one item each.
This is the one case where a function holds its input. FUN-11 still applies to its results. When the
type of the parameter is `[object]`, decide what one element that arrives alone means. Write that
decision into the function.

A whole input can itself be one object, such as an envelope with a `value` property or a JSON
string. The function folds it when it arrives, so several piped whole inputs still give one result
each. Check for `[string]` and `[hashtable]` before you check for `IEnumerable`. A string enumerates
as characters and a hashtable as entries, but each is one object. Test both paths, as TST-44
requires.

`Get-FoldedOutcome` stands for the module's own function that folds a set into one outcome:

```powershell
function ConvertTo-Outcome {
    [CmdletBinding()]
    [OutputType('Module.Outcome')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [AllowNull()]
        [object]$InputObject
    )

    begin {
        # Elements piped in one at a time are held here and folded together in end
        $loose = [System.Collections.Generic.List[object]]::new()
    }

    process {
        # A lone element is a single object without the envelope's value property. A string is
        # IEnumerable (of characters) and a hashtable is IEnumerable (of entries), so both are
        # settled before the enumerable check.
        $isLoneElement = ($null -ne $InputObject -and $InputObject -isnot [string] -and
            ($InputObject -is [hashtable] -or $InputObject -isnot [System.Collections.IEnumerable]))
        if ($isLoneElement) {
            if ($InputObject -is [hashtable]) {
                $isLoneElement = -not $InputObject.ContainsKey('value')
            } else {
                $isLoneElement = -not $InputObject.PSObject.Properties['value']
            }
        }

        if ($isLoneElement) {
            $loose.Add($InputObject)
        } else {
            # A whole input arrived at once: a collection by parameter, an envelope, a JSON string
            Get-FoldedOutcome -Response $InputObject
        }
    }

    end {
        if ($loose.Count -gt 0) {
            Get-FoldedOutcome -Response $loose.ToArray()
        }
    }
}
```

The sample ran on PowerShell 7.6 and Windows PowerShell 5.1. Three elements gave one outcome, piped
and by parameter. Two piped envelopes or two piped JSON strings gave two.

**FUN-26.** The same JSON reaches a function in two shapes. `ConvertFrom-Json` returns objects, or
dictionaries with `-AsHashtable` (PowerShell 7 only). `Invoke-MgGraphRequest` returns dictionaries
unless `-OutputType PSObject` is passed. A fixture that is read back from disk comes through
`ConvertFrom-Json`. The table was measured on PowerShell 7.6 and Windows PowerShell 5.1:

| Read | Dictionary | Object |
| --- | --- | --- |
| `$data['value']` | The value | `$null`, or a strict-mode error |
| `$data.value` | The value | The value |
| `$data.missing` | `$null`, or a strict-mode error | `$null`, or a strict-mode error |
| `$data.Count` | The entry named `Count` when there is one, otherwise the number of entries | The property when there is one. Otherwise `1` on PowerShell 7, and `$null` or a strict-mode error on 5.1 |

Without strict mode, code written for one shape computes from `$null` when it meets the other, and
nothing fails. One private accessor removes the difference:

```powershell
function Get-ResponseProperty {
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [AllowNull()]
        [object]$InputObject,

        [Parameter(Mandatory)]
        [string]$Name
    )

    if ($null -eq $InputObject) {
        return $null
    }

    if ($InputObject -is [System.Collections.IDictionary]) {
        if ($InputObject.Contains($Name)) {
            return $InputObject[$Name]
        }
        return $null
    }

    $property = $InputObject.PSObject.Properties[$Name]
    if ($null -ne $property) {
        return $property.Value
    }
    return $null
}
```

Like any function, the accessor unrolls a collection that it returns, so wrap a read of a collection
in `@()` (STY-42). Test the public function with both shapes. Keep fixtures real: a recorded
response with its identifiers rewritten.

**FUN-27.** This was measured on PowerShell 7.6 and Windows PowerShell 5.1. An optional `[string]`
that the caller omitted is `''`, even when it has `[ValidateNotNullOrEmpty()]`. A mandatory
`[string]` accepts `'   '`. When a function passes on the empty value, the other command can fail
with `Cannot bind argument to parameter 'Server' because it is an empty string`. When the parameter
`Server` is optional, the other command accepts the value without an error.

```powershell
$server = $ServerName.Trim()
if (-not $server) {
    $exception = [System.ArgumentException]::new('ServerName cannot be empty or whitespace.')
    $category = [System.Management.Automation.ErrorCategory]::InvalidArgument
    $errorRecord = [System.Management.Automation.ErrorRecord]::new(
        $exception, 'ServerNameEmpty', $category, $ServerName)
    $PSCmdlet.ThrowTerminatingError($errorRecord)
}

$connection = Connect-Database -Server $server -ErrorAction Stop
```

**FUN-28.** A CSV header or a JSON key can contain `[`, `]`, `*`, or `?`. As a pattern, `Price[USD]`
matches the columns `PriceU` and `PriceS`, and not the column `Price[USD]` itself. In rows that have
the three columns, the parameters do this with the name `Price[USD]`:

- `-ExcludeProperty` keeps `Price[USD]` and removes the other columns, and no error appears.
- `Where-Object`, `Group-Object`, `Compare-Object`, `-ExpandProperty`, and `-MemberName` raise or
  write an error.
- Each other one uses the other columns, and no error appears.

`$row.$name` and `$row.PSObject.Properties[$name].Value` read the column itself.

Without a second column that the pattern matches, `Select-Object -Property` and `Where-Object` with
`-EQ` also give a wrong result. Only `Where-Object` under strict mode writes an error.

`[WildcardPattern]::Escape()` does not repair the calls. With the escaped name, each call except
`-ExcludeProperty` gives a wrong result or no result, often without an error. A script block that
reads the property gives the right result with each command:

```powershell
$getValue = { $_.PSObject.Properties[$name].Value }

$sorted = $rows | Sort-Object -Property $getValue -Descending
$groups = $rows | Group-Object -Property $getValue
$total = ($rows | ForEach-Object -Process $getValue | Measure-Object -Sum).Sum
$column = $rows | Select-Object -Property @{ Label = $name; Expression = $getValue }
$matching = $rows | Where-Object { $_.PSObject.Properties[$name].Value -eq 3 }
$values = $rows | ForEach-Object -Process $getValue
$differences = Compare-Object -ReferenceObject $rows -DifferenceObject $otherRows -Property $getValue
```

`ForEach-Object -Process $getValue` replaces `-ExpandProperty` and `-MemberName`. `Format-Table`,
`Format-List`, and `ConvertTo-Html` also accept the calculated property of the fourth line. The key
is `Label` because `ConvertTo-Html` on Windows PowerShell 5.1 ends with the error
`DictionaryKeyIllegal` for the key `Name`. The other three commands and PowerShell 7 accept `Name`
as well.

`-GroupBy` of each `Format-` command accepts that calculated property too, and its label is the
heading of each group. `Join-String -Property $getValue` joins the values of the column.

To remove the column, build the object without it. `-Property` and `-ExcludeProperty` would read the
given names as patterns again:

```powershell
$kept = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::OrdinalIgnoreCase)
foreach ($property in $row.PSObject.Properties) {
    if (-not [string]::Equals($property.Name, $name, [System.StringComparison]::OrdinalIgnoreCase)) {
        $kept[$property.Name] = $property.Value
    }
}
```

The dictionary has a comparer for the reason that the copy under FUN-13 has one: the column names
are data. A name that the code itself writes, such as `-Property Name`, is not data and is passed as
it is.

**FUN-30.** `ShouldProcess` gives the caller `-WhatIf` and `-Confirm`:

```powershell
function Remove-StaleReport {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)]
        [string]$LiteralPath,

        [ValidateRange(1, 3650)]
        [int]$OlderThanDays = 30
    )

    $cutoff = (Get-Date).AddDays(-$OlderThanDays)
    $staleFiles = Get-ChildItem -LiteralPath $LiteralPath -File -ErrorAction Stop |
        Where-Object { $_.Extension -eq '.html' -and $_.LastWriteTime -lt $cutoff }

    foreach ($file in $staleFiles) {
        if ($PSCmdlet.ShouldProcess($file.FullName, 'Remove report')) {
            Remove-Item -LiteralPath $file.FullName -ErrorAction Stop
        }
    }
}
```

**FUN-31.** A read-only function has nothing to confirm. If it wraps its query in `ShouldProcess()`,
`-WhatIf` makes the query return nothing. If it declares the attribute and never calls
`ShouldProcess()`, PSScriptAnalyzer reports `PSShouldProcess`.

**FUN-32.** `Read-Host` and `$PSCmdlet.ShouldContinue()` cannot be answered in an unattended
session: the prompt fails, returns nothing, or waits. `-Force` is how a scheduled job says yes. See
SEC-05 for values that are missing.

**FUN-33.** This was measured on PowerShell 7.6 and Windows PowerShell 5.1. Under `-WhatIf`,
`$items | ForEach-Object -MemberName Name` returns nothing, because that parameter set calls
`ShouldProcess` for each object. But `$items | ForEach-Object { $_.Name }` returns the names. A
script that the function calls also runs its cmdlets under `-WhatIf`, even when the script does not
declare `SupportsShouldProcess`. A release script depends on this. See MOD-14 in
`.github/instructions/powershell-modules.instructions.md`.
