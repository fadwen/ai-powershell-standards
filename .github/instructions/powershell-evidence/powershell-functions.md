# Evidence for the PowerShell function rules

This file has the measurements behind the notes in
`.github/instructions/powershell-functions.instructions.md`. It contains no rules. Read it to check
or dispute a statement, or before you measure one again. No agent loads it automatically.

Each heading names the rule. "The sample" is the code under the same rule in that file.

## FUN-07

Measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1, for two calculated
properties that a loop builds for the columns `A` and `B` of a row with the values 1 and 2, as in
the first sample. Without `.GetNewClosure()` both properties read column `B` and the result was 2
and 2. With it the result was 1 and 2.

Measured on the same three versions, for blocks that a function of a module makes in a loop:

| The block | Without `.GetNewClosure()` | With it |
| --- | --- | --- |
| Calls a private function of the module | Runs, with the last value | `CommandNotFoundException` |
| The same call in a calculated property | The last column, twice | An empty value, and no error |
| Reads a `$script:` variable of the module | The value | Empty, also under strict mode |
| Calls a command that the function captured, and reads its local copy | Runs, with the last value | Runs, with its own value |

The second row is the first sample with a private function in it, and it fails without a word. The
last row is the way round it, and the second sample shows it.

Measured on PowerShell 7.6.11 and Windows PowerShell 5.1 with `Start-Job` in the loop: the block
read an empty `$name` with and without `.GetNewClosure()`, and `$using:name` gave `A` and `B`
(FUN-05).

## FUN-13

Measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1: a function that added a
`Key` property to its input with `Add-Member` left that property on the caller's object, and a
second call with the same object wrote the error `MemberAlreadyExists`. A function that builds a new
object left the caller's object as it was, and the second call gave the same result as the first.

Without the `PSTypeName` key, the copy of an object of the type `Contoso.Record` had only the type
names of a `PSCustomObject`.

Measured on the same three versions for an input with four properties, whose names are `e` with an
acute accent as one character and as two, and `ab` with and without a soft hyphen after it: with
`[ordered]@{}` in place of the dictionary of the first sample, the copy had all four on PowerShell 7
and only the second of each pair on Windows PowerShell 5.1, with no error. With the comparer it had
all four on the three versions.

For an input whose `Tags` property holds a `List[string]`, the `Tags` of the copy was the same list.
With `$copy['Tags'] = [System.Collections.Generic.List[string]]::new([string[]]$item.Tags)`, an
added tag left the caller's list as it was.

For `@{ Name = 'n' }` the loop of the first sample copied seven members of the dictionary, such as
`Keys`, `Values`, and `Count`, and no `Name`.

A source with five keys under an ordinal comparer, the four names above and `AB`, kept all five in
the copy of the second sample on the three versions. Copied into `[ordered]@{}` it kept four on
PowerShell 7 and two on Windows PowerShell 5.1.

## FUN-28

Measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1, for rows with the
properties `Price[USD]`, `PriceU`, and `PriceS`, where `$name` holds `Price[USD]`:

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
| `$row.$name` and `$row.PSObject.Properties[$name].Value` | The value of `Price[USD]` |

The rows were four, and each of the three columns puts them in another order, so the order that
`Sort-Object` returned could be read: it was that of `PriceS` on all three versions, for three
orders of the input.

For an object that has `Price[USD]` with the value 3 and no second column that the pattern matches,
`Where-Object -Property $name -EQ -Value 3` returned no row, and outside strict mode it wrote no
error. `Select-Object -Property $name` returned an object without properties on PowerShell 7, and
the `Price[USD]` column on 5.1.

With the name that `[WildcardPattern]::Escape()` returned, `Select-Object` returned a property whose
name holds the backticks, `Measure-Object` ended with an error, `Group-Object` returned one group
without a name, and `Where-Object` returned no rows. `Sort-Object` did not sort: PowerShell 7
returned the rows in the order in which they came, and 5.1 in an order that matched no column and
changed with the input. A script block that reads the property gave the right result with each
command, on all three versions.
