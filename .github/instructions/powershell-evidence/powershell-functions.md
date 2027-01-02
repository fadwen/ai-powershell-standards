# Evidence for the PowerShell function rules

This file has the measurements behind the notes in
`.github/instructions/powershell-functions.instructions.md`. It contains no rules. Read it to check
or dispute a statement, or before you measure one again. No agent loads it automatically.

Each heading names the rule. "The sample" is the code under the same rule in that file.

## FUN-07

Measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1, with the first sample.
The loop builds two calculated properties, for the columns `A` and `B` of a row with the values 1
and 2. Without `.GetNewClosure()` both properties read column `B` and the result was 2 and 2. With
it the result was 1 and 2.

Measured on the same three versions, for blocks that a function of a module makes in a loop:

| The block | Without `.GetNewClosure()` | With it |
| --- | --- | --- |
| Calls a private function of the module | Runs, with the last value | `CommandNotFoundException` |
| The same call in a calculated property | The last column, twice | An empty value, and no error |
| Reads a `$script:` variable of the module | The value | Empty, also under strict mode |
| Calls a command that the function captured, and reads its local copy | Runs, with the last value | Runs, with its own value |

The second row is the first sample with a private function in it, and it fails without a word. The
last row is the way round it, and the second sample shows it.

This was measured on PowerShell 7.6.11 and Windows PowerShell 5.1, with `Start-Job` in the loop. The
block read an empty `$name` with and without `.GetNewClosure()`. `$using:name` gave `A` and `B`
(FUN-05).

The results of this section were the same with strict mode off and with
`Set-StrictMode -Version Latest` in the module. They were also the same under the error preferences
`Continue` and `Stop`. The closed block also read an empty `$script:` variable when the session itself had strict
mode, so strict mode does not show the mistake.

## FUN-13

This was measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1. A function
that added a `Key` property to its input with `Add-Member` left that property on the caller's
object. A second call with the same object wrote the error `MemberAlreadyExists`. A function that
builds a new object left the caller's object as it was, and the second call gave the same result as
the first.

Without the `PSTypeName` key, the copy of an object of the type `Contoso.Record` had only the type
names of a `PSCustomObject`.

Measured on the same three versions for an input with four properties. Two of the names are `e` with
an acute accent, as one character and as two. The other two are `ab` with and without a soft hyphen
after it.

The test had `[ordered]@{}` in place of the dictionary of the first sample. The copy then had all
four on PowerShell 7. On Windows PowerShell 5.1 it had only the second of each pair, with no error.
With the comparer, it had all four on the three versions.

For an input whose `Tags` property has a `List[string]`, the `Tags` of the copy was the same list.
With `$copy['Tags'] = [System.Collections.Generic.List[string]]::new([string[]]$item.Tags)`, an
added tag left the caller's list as it was.

For `@{ Name = 'n' }` the loop of the first sample copied seven members of the dictionary, such as
`Keys`, `Values`, and `Count`, and no `Name`.

Another source had five keys under an ordinal comparer: the four names above and `AB`. The copy of
the second sample kept all five on the three versions. Copied into `[ordered]@{}`, the source kept
four on PowerShell 7 and two on Windows PowerShell 5.1.

The results of this section were the same with and without strict mode. The error preference changes
one of them. Under `Stop`, the second call of the function with `Add-Member` ends with the error
`MemberAlreadyExists`. Under `Continue`, it writes the error and continues.

## FUN-28

Measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1, for rows with the
properties `Price[USD]`, `PriceU`, and `PriceS`, where `$name` is `Price[USD]`:

| Call | Result |
| --- | --- |
| `Select-Object -Property $name` | The columns `PriceU` and `PriceS`, no error |
| `Select-Object -Property * -ExcludeProperty $name` | Keeps `Price[USD]` and drops `PriceU` and `PriceS`, no error |
| `Format-Table`, `Format-List`, and `ConvertTo-Html` with `-Property $name` | The columns `PriceU` and `PriceS`, no error |
| `Measure-Object -Property $name -Sum` | The sums of `PriceU` and of `PriceS`, no error |
| `Sort-Object -Property $name -Descending` | The order of `PriceS`, no error |
| `Where-Object -Property $name -EQ -Value 3` | No rows, and the error `AmbiguousPropertyName` for each row |
| `Group-Object -Property $name`, `Compare-Object -Property $name` | The error `ExpressionGlobbing2` |
| `Select-Object -ExpandProperty $name` | The error `MutlipleExpandProperties` for each row |
| `ForEach-Object -MemberName $name` | The error `AmbiguousPropertyOrMethodName` for each row |
| `Format-Table`, `Format-List`, `Format-Wide`, and `Format-Custom` with `-Property Id -GroupBy $name` | Groups by `PriceU`, no error |
| `Format-Wide -Property $name` | The values of `PriceU`, no error |
| `Format-Custom -Property $name` | The properties `PriceU` and `PriceS`, no error |
| `Join-String -Property $name` | The values of `PriceU`, no error. Windows PowerShell 5.1 does not have the command |
| Each of the four `Format-` commands with `-Property * -ExcludeProperty $name` | Keeps `Price[USD]` and drops `PriceU` and `PriceS`, no error. Only PowerShell 7.7.1 has the parameter |
| `Format-Wide -ExcludeProperty $name` | The values of `Price[USD]`, no error, on PowerShell 7.7.1. For rows that also have `Id`, the values of `Id` |
| `Get-Member -Name $name`, also with `-MemberType NoteProperty` | The members `PriceS` and `PriceU`, no error |
| `Get-Member -Name $name`, for an object that has only `Price[USD]` | Nothing, no error |
| `Update-List -Property $name -Add 9` | Adds to the list in `Price[USD]`. This parameter reads the name as it is |
| `$row.$name` and `$row.PSObject.Properties[$name].Value` | The value of `Price[USD]` |

The rows from `-GroupBy` to `Get-Member`, apart from the two of `-ExcludeProperty`, used two input
objects that also have a property `Id`.

The results were the same with and without strict mode. For the calls down to `ForEach-Object`,
there were four rows, and each of the three columns puts them in another order. Thus the order that
`Sort-Object` returned could be read. It was that of `PriceS` on all three versions, for three orders
of the input.

The calls had other results for an object that has `Price[USD]` with the value 3 and no second
column that the pattern matches:

- `Select-Object -Property $name` returned an object without properties on PowerShell 7. On 5.1 the
  object had the property `Price[USD]`, and its value was `$null`. It wrote no error, with and
  without strict mode.
- `Where-Object -Property $name -EQ -Value 3` returned no row. Outside strict mode it wrote no
  error, and under strict mode it wrote the error `PropertyNotFound`.

The next table has the results for the name that `[WildcardPattern]::Escape()` returned, for rows
with the same three properties and on the same three versions:

| Call with the escaped name | Result | Error outside strict mode | Error under strict mode |
| --- | --- | --- | --- |
| `Select-Object -Property` | A property whose name contains the backticks, without a value | None | None |
| `Select-Object -Property * -ExcludeProperty` | Drops `Price[USD]` and keeps the other columns | None | None |
| `Select-Object -ExpandProperty` | Nothing | `ExpandPropertyNotFound` for each row | The same |
| `Measure-Object -Sum -Property` | Nothing | None on PowerShell 7, `GenericMeasurePropertyNotFound` on 5.1 | `GenericMeasurePropertyNotFound` |
| `Sort-Object -Descending -Property` | On PowerShell 7 the order in which the rows came, on 5.1 an order that changed with the input | None | None |
| `Where-Object -EQ -Value 3 -Property` | No rows | None | `PropertyNotFound` for each row |
| `Group-Object -Property` | One group without a name | None | None |
| `Compare-Object -Property` | No difference, for two sets that differ in the column | None | None |
| `ForEach-Object -MemberName` | An empty value for each row | None | `PropertyOrMethodNotFound` for each row |
| Each of the four `Format-` commands with `-Property Id -GroupBy` | No groups and no heading | None | None |
| `Format-Table -Property` | A column whose name contains the backticks, without a value | None | None |
| `Format-List -Property`, `Format-Wide -Property` | Nothing | None | None |
| `Format-Custom -Property` | Each object without properties | None | None |
| `ConvertTo-Html -Fragment -Property` | An empty table | None | None |
| `Join-String -Property`, on PowerShell 7.6.11 and 7.7.1 | An empty string for each row | None | None |
| Each of the four `Format-` commands with `-Property * -ExcludeProperty`, on PowerShell 7.7.1 | Drops `Price[USD]` and keeps the other columns | None | None |
| `Get-Member -Name` | Nothing | None | None |

`-ExcludeProperty`, of `Select-Object` and of the `Format-` commands, is the only one that took the
escaped name as the column. A script block that reads the property gave the right result with each
command, on all three versions.

The list of the rule was compared with the parameters of the cmdlets in three modules, on the three
versions. The modules were `Microsoft.PowerShell.Utility`, `Microsoft.PowerShell.Core`, and
`Microsoft.PowerShell.Management`. The comparison took each parameter whose name contains
`Property`, `GroupBy`, or `MemberName`. Among those, the parameters in the two tables are the ones
that take the name of a property of an input object.

A filter on the name of a parameter does not find each one. `-Name` of `Get-Member` takes the name
of a member, and a review of the change found it. A second comparison, on PowerShell 7.7.1, took
each cmdlet of the three modules that has an `-InputObject` parameter. It listed the parameters of
those cmdlets with another name whose type is a string, an object, or an array of one of them. In
that list, `-Name` of `Get-Member` was the only one that reads the name of a member of the input
object as a pattern.

`-QuoteFields` of `ConvertTo-Csv` put the quotes around the column `Price[USD]`, so it reads the
name as it is. `$rows.ForEach($name)` returned the values of `Price[USD]`.

With `-GroupBy @{ Label = $name; Expression = $getValue }`, each of the four `Format-` commands
grouped by the values of `Price[USD]`, with that name as the heading, on the three versions.
`Join-String -Property $getValue` joined the values of `Price[USD]` on PowerShell 7.6.11 and 7.7.1.

`Format-Table`, `Format-List`, and `ConvertTo-Html` with the calculated property of the sample each
showed the column `Price[USD]` with its value. The object that the last sample builds had the
columns `Id`, `PriceU`, and `PriceS`.
