# Pester 6 Assertion Guide

This guide is the reference for the `Should-*` assertions. The rules are TST-10 to TST-17 in the
[Pester rules](../powershell-pester.instructions.md). The guide has the detail behind them. Every
statement about behavior was measured on Pester 6.3.0. Unless the text names a condition, the results
were the same in these cases:

- On PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1.
- With and without strict mode.
- Under the error preferences `Continue` and `Stop`.

## Which Syntax To Use

Pester 6 has two assertion styles: the `Should-*` commands (`Should-Be`) and the classic operator
(`Should -Be`). TST-10 decides between them:

- In a new file, use `Should-*`.
- In an existing file, keep the style that it already has.
- Never use both in one file.

With `Should.DisableV5 = $true`, every classic assertion fails with
`Pester Should -Be syntax is disabled`. While any test file uses that style, leave the setting at
its default.

## What The Should-* Assertions Change

- Each assertion does one job, so its options are its own (`Should-BeString -IgnoreWhitespace`). Its
  failure message is specific too. For example, it can show one of these:
  - For a string, a caret under the first character that differs.
  - For a long string, a line diff.
  - For a collection, the expected and the actual item at each index that differs.
- `-Expected` decides how Pester compares the values. `1 | Should-Be $true` and `'1' | Should-Be 1`
  both pass. When the type matters, assert the type as well.
- Every assertion of a family uses the same rules for `$null`, an empty collection, and a
  single-item array. The table under "Pipeline Or -Actual" lists them.
- A value assertion refuses a collection as `-Expected`. `Should-Be -Expected @(1, 2)` is an error
  that names `Should-BeCollection`.
- You can add assertions of your own. See the [custom assertion guide](./custom-assertions.md).

## Pipeline Or -Actual

An assertion takes the value under test from the pipeline or from `-Actual`:

```powershell
1 | Should-Be -Expected 1
Should-Be -Actual 1 -Expected 1
```

The pipeline unrolls its input, and the two kinds of assertion read the result differently:

| Piped input | A value assertion sees | A collection assertion sees |
| --- | --- | --- |
| `1` or `@(1)` | `1` | one item |
| `@()` | `$null` | no items |
| `$null` | `$null` | one item, which is `$null` |
| `1, 2, 3` | one `[Object[]]`, and the failure message says so | three items |
| `[int[]](1, 2)` | `[Object[]]`. The element type is lost | two items |

When the exact type of a value matters, pass the value with `-Actual`:

```powershell
Should-HaveType -Actual ([int[]](1, 2)) -Expected ([int[]])
```

When a value assertion fails on a piped collection, the message ends with a hint. The hint explains
what the pipeline did and names `-Actual`.

## Migration Map: Should -Be To Should-*

| Classic | Pester 6 | Notes |
| --- | --- | --- |
| `Should -Be $x` | `Should-Be $x` | |
| `Should -Not -Be $x` | `Should-NotBe $x` | |
| `Should -BeExactly $x` | `Should-BeString $x -CaseSensitive` | For strings |
| `Should -BeOfType [T]` | `Should-HaveType ([T])` | Not with `[PSCustomObject]`. See Types |
| `Should -Not -BeOfType [T]` | `Should-NotHaveType ([T])` | |
| `Should -Match 'regex'` | `Should-MatchString 'regex'` | |
| `Should -Not -Match 'regex'` | `Should-NotMatchString 'regex'` | |
| `Should -BeLike 'pat*'` | `Should-BeLikeString 'pat*'` | |
| `Should -BeTrue` / `-BeFalse` | `Should-BeTrue` / `Should-BeFalse` | Only a real `[bool]` passes |
| `Should -BeNullOrEmpty` | `Should-BeNull`, `Should-BeEmptyString`, or `Should-BeFalsy` | No single equivalent |
| `Should -Not -BeNullOrEmpty` | `Should-NotBeNull`, `Should-NotBeEmptyString`, or `Should-BeTruthy` | No single equivalent |
| `Should -BeGreaterThan $x` | `Should-BeGreaterThan $x` | |
| `Should -BeLessThan $x` | `Should-BeLessThan $x` | |
| `Should -BeGreaterOrEqual $x` | `Should-BeGreaterThanOrEqual $x` | Name changed |
| `Should -BeLessOrEqual $x` | `Should-BeLessThanOrEqual $x` | Name changed |
| `Should -Contain $item` | `Should-ContainCollection $item` | |
| `$item \| Should -BeIn $list` | `$list \| Should-ContainCollection $item` | The list is piped. `$list \| Should-Any { $_ -eq $item }` also works |
| `Should -HaveCount 3` | `Should-BeCollection -Count 3` | |
| `Should -Throw '*msg*'` | `Should-Throw -ExceptionMessage '*msg*'` | Both need the wildcards |
| `Should -Invoke Cmd` | `Should-Invoke Cmd` | |
| `Should -Not -Invoke Cmd` | `Should-NotInvoke Cmd` | |
| `Should -InvokeVerifiable` | `Should-Invoke -Verifiable` | |
| `Should -HaveParameter Name` | `Should-HaveParameter -ParameterName Name` | |
| `$path \| Should -Exist` | `Test-Path -LiteralPath $path \| Should-BeTrue` | There is no `Should-Exist` |

`Should -BeNullOrEmpty` asked three questions at once. Choose the assertion for the question that
you mean:

```powershell
$result.Error | Should-BeNull
$result.Name | Should-BeEmptyString
$result.Items | Should-BeFalsy
```

`Should-BeFalsy` passes for `$null`, `''`, `0`, `$false`, and `@()`. `'' | Should-BeNull` fails, and
so does `$null | Should-BeEmptyString`.

A file that keeps the classic style keeps `Should -Exist`. Pester 6 gave it a `-LiteralPath` switch.
For a path that contains brackets, `$path | Should -Exist -LiteralPath` passes. Without the switch,
the assertion reads the brackets as a wildcard and fails.

## The Four Families

| Family | Examples | Use for |
| --- | --- | --- |
| Value, generic | `Should-Be`, `Should-NotBe`, `Should-BeGreaterThan`, `Should-BeSame`, `Should-BeNull`, `Should-HaveType` | One value, compared the way the PowerShell operators compare |
| Value, typed | `Should-BeString`, `Should-MatchString`, `Should-BeLikeString`, `Should-BeTrue`, `Should-BeFalsy`, `Should-BeBefore`, `Should-BeFasterThan` | One value of a known type, with options for that type |
| Collection, generic | `Should-BeCollection`, `Should-ContainCollection`, `Should-NotContainCollection` | The same items in the same order, or a sub-collection in order |
| Collection, combinator | `Should-All`, `Should-Any` | A condition on every item, or on at least one |

There are also assertions for errors (`Should-Throw`), mocks (`Should-Invoke`, `Should-NotInvoke`),
command metadata (`Should-HaveParameter`), hashtables (`Should-BeHashtable`), and deep comparison
(`Should-BeEquivalent`).

## Common Patterns

### Strings

```powershell
'  hello ' | Should-BeString 'hello' -TrimWhitespace
'a  b' | Should-BeString 'a b' -IgnoreWhitespace
'Hello' | Should-BeString 'Hello' -CaseSensitive
$name | Should-MatchString '^[A-Z][a-z]+$'
$path | Should-BeLikeString '*.json'
```

`Should-Be`, `Should-BeString`, and `Should-BeLikeString` ignore case. `Should-BeString` and
`Should-BeLikeString` take `-CaseSensitive`.

`Should-Be`, `Should-BeString`, `Should-NotBe`, and `Should-NotBeString` compare by the rules of a
language, also with `-CaseSensitive` (STY-24). Such a comparison ignores some characters, for
example a soft hyphen. It also takes a composed and a decomposed accented letter as equal.
`Should-BeEquivalent`, `Should-BeCollection`, and `Should -BeExactly` compare strings the same way.

`Should-BeLikeString` compares that way on PowerShell 7, and not on Windows PowerShell 5.1.
`Should-MatchString` does not compare that way: with an escaped pattern, it failed for such texts on
each version. The measurements are under TST-11 in
`.github/instructions/powershell-evidence/powershell-pester.md`.

When the actual value was read from a file, use `-NormalizeLineEnding`. The switch treats `` `n ``
and `` `r`n `` as equal. The test then does not depend on the platform that wrote the file:

```powershell
Get-Content -LiteralPath $reportPath -Raw | Should-BeString $expected -NormalizeLineEnding
```

Some text must be the expected text character for character. Examples are a generated file, an
installed file, and a rendered template. For such text, add an ordinal comparison after
`Should-BeString`. `Should-BeString` comes first, because its failure shows where the texts differ:

```powershell
$actual = (Get-Content -LiteralPath $reportPath -Raw).Replace("`r`n", "`n")
$actual | Should-BeString $expected -CaseSensitive
[string]::Equals($actual, $expected, [System.StringComparison]::Ordinal) | Should-BeTrue
```

The sample normalizes the line endings itself (STY-34), and `$expected` has `` `n `` only.

`Should-NotBeString` takes the same switches, and its `-Expected` is mandatory.

#### Long Strings

From 6.2, a failed `Should-BeString` prints a line diff in place of the caret when both of these
conditions are true:

- The strings have more than one line.
- The strings have more than 10 lines or more than 120 characters.

Pester 6.1 prints the caret for the same strings. In the diff, the expected line numbers are on the
left and the actual line numbers are on the right. The output thus stays readable when one string
has lines that the other does not have:

```text
Expected strings to be the same, but they were different.
Expected length: 309
Actual length:   296
Expected 11 line(s), actual 11 line(s).
1 region differs.

   3  3 |   line 3 of the expected text
   4  4 |   line 4 of the expected text
   5    | - line 5 of the expected text
      5 | + line 5 CHANGED
   6  6 |   line 6 of the expected text
   7  7 |   line 7 of the expected text
```

Pester expands only the lines that differ. In these lines, it draws a tab or a trailing space as a
visible symbol. It prints the unchanged lines around them as they are, without escape codes.

Thus use `Should-BeString` to show where a rendered template or a generated file differs.
`Should-Be` prints both strings in full. Neither is an exact comparison. For exact text, add the
ordinal comparison that "Strings" shows.

### Booleans And Null

```powershell
$result.IsReady | Should-BeTrue
$result.Error | Should-BeNull
$result.Name | Should-NotBeEmptyString
```

`Should-BeTrue` and `Should-BeFalse` pass only for a `[bool]`: `1 | Should-BeTrue` fails. When any
value that PowerShell converts to that Boolean is sufficient, use `Should-BeTruthy` and
`Should-BeFalsy`.

An empty array reaches a value assertion as `$null`, so `@() | Should-BeNull` passes and
`@() | Should-NotBeNull` fails. To assert that a command returned something, assert the number of
results (TST-12).

### Types

```powershell
$result | Should-HaveType 'ModuleName.Thing'
$result.RetryCount | Should-HaveType ([int])
$result | Should-NotHaveType ([hashtable])
```

Pester compares a string argument with the type of the object and with its `PSTypeName`. Thus assert
a custom object by the name that its function gives it (TST-13). Related facts:

- `Should-HaveType ([PSCustomObject])` passes for every piped value, also for `5`. Some objects have
  no type name of their own, such as the output of `ConvertFrom-Json`. For such an object, pass the
  full name as a string. `Should-HaveType 'System.Management.Automation.PSCustomObject'` fails for a
  number, a string, and a hashtable.
- `PSTypeName` is not a property. `$result.PSTypeName` is `$null`, and an error under strict mode. The
  name is `$result.PSObject.TypeNames[0]`.
- A piped array arrives as `[Object[]]`. Assert a typed array with `-Actual`, as shown under
  "Pipeline Or -Actual".

### Collections

```powershell
$names | Should-BeCollection @('alpha', 'beta')
$names | Should-BeCollection -Count 2
$names | Should-All { $_ -like '*a' }
$names | Should-Any { $_ -eq 'beta' }
$names | Should-ContainCollection @('alpha', 'beta')
$names | Should-ContainCollection @('beta', 'alpha') -IgnoreOrder
$names | Should-NotContainCollection @('gamma')
```

The Pester rules list the results that matter most. `Should-BeCollection` compares the items in
order, unless you pass `-IgnoreOrder`. `Should-All` fails on an empty input. This table has more
results:

| Assertion | Behavior |
| --- | --- |
| `1, 1, 2 \| Should-BeCollection @(1, 2, 2) -IgnoreOrder` | Fails. Each value must occur the same number of times. |
| `1, 2, 3 \| Should-BeCollection @(1, 2)` | Fails. The counts differ. |
| `$null \| Should-BeCollection -Count 0` | Fails. `$null` is one item. Pipe `@()` for an empty collection. |
| `'a' \| Should-BeCollection -Count 1` | Passes. |
| `'a', 'b', 'c' \| Should-ContainCollection @('a', 'c')` | Passes. The items must appear in this order. Gaps are allowed. |
| `'a', 'b', 'c' \| Should-ContainCollection @('c', 'a')` | Fails. It passes with `-IgnoreOrder`. |

`Should-BeCollection` with the expected items asserts their order (TST-14). Its message names the
expected and the actual item at each index that differs. Pester 6.2.0 does not compare the order and
has no `-IgnoreOrder`. There, assert the number of items. Then assert each element.

That second form also asserts the order of objects by one property. For a list of strings, one
assertion on the joined text shows the whole sequence when it fails:

```powershell
$calls | Should-BeCollection @('Connect', 'Query', 'Disconnect')

$result | Should-BeCollection -Count 2
$result[0].Name | Should-Be 'beta'
$result[1].Name | Should-Be 'alpha'

$calls -join ', ' | Should-Be 'Connect, Query, Disconnect'
```

The script block of `Should-All` can contain assertions. When one of them fails, the message of
`Should-All` includes its reason:

```powershell
$results | Should-All { $_.State | Should-Be 'ready' }
```

When the source has no defined order, use `-IgnoreOrder` on `Should-BeCollection` and on
`Should-ContainCollection` (TST-14). The keys of a hashtable are such a source.

### Errors

`Should-Throw` takes the script block from the pipeline and can match the message, the type, or the
error ID:

```powershell
{ throw 'kaboom' } | Should-Throw -ExceptionMessage 'kaboom'
{ throw 'the disk is full' } | Should-Throw -ExceptionMessage '*disk*'

{ Get-Thing -Name 'alpha' -ErrorAction Stop } |
    Should-Throw -ExceptionType ([System.InvalidOperationException])

{ Get-Thing -Name 'alpha' -ErrorAction Stop } |
    Should-Throw -FullyQualifiedErrorId 'ThingReadFailed,Get-Thing'
```

- `-ExceptionMessage` and `-FullyQualifiedErrorId` compare with `-like` against the whole value, and
  they ignore case. Without wildcards, the pattern must equal the whole message, and
  `'ThingReadFailed'` does not match `'ThingReadFailed,Get-Thing'`. For a partial match, write
  `'*disk*'` or `'ThingReadFailed*'` (TST-15). The classic `Should -Throw 'text'` compares the same
  way.
- `-ExceptionType` passes for the type that you give and for a type that derives from it. The
  parameter compares the outer exception.
- PowerShell wraps the failure of a .NET method call in a `MethodInvocationException`. The error
  record that `Should-Throw` returns always has this wrapper. `-ExceptionType` and
  `-ExceptionMessage` of Pester 6.2.0 also compare the wrapper in each case. Those of Pester 6.3.0
  compare the exception that the method raised in two cases:
  - A bare `throw` in the `catch` around the call passed the failure on.
  - Neither an advanced function nor a `throw $_` stands between the call and `Should-Throw`. A
    `[Parameter()]` attribute makes a function advanced, as `[CmdletBinding()]` does.
- `-Because` has no position, so write its name. The positional arguments are the message, the error
  ID, and the type, in that order.
- `Should-Throw` returns the error record, so a test can assert more about it:

```powershell
$failure = { Export-Thing -Thing $things -LiteralPath $missingPath } |
    Should-Throw -ExceptionType ([System.Management.Automation.MethodInvocationException])

$failure.Exception.InnerException | Should-HaveType ([System.IO.DirectoryNotFoundException])
```

Because the comparison is `-like`, the characters `[ ] * ?` in the expected message are wildcards. A
message that contains brackets does not match itself until you escape the brackets:

```powershell
{ throw 'value is [1]' } | Should-Throw -ExceptionMessage 'value is `[1]'

$pattern = [System.Management.Automation.WildcardPattern]::Escape('value is [1]')
{ throw 'value is [1]' } | Should-Throw -ExceptionMessage $pattern
```

When the expected and the actual message differ only in those characters, the failure message says
so.

#### Code That Must Not Fail

There is no `Should-NotThrow` (TST-16). Call the command in the test, with `-ErrorAction Stop`:

```powershell
It 'Accepts a name with a hyphen' {
    $null = Get-Thing -Name 'alpha-2' -ErrorAction Stop
}
```

Any error then fails the test. Without `-ErrorAction Stop`, the command only writes a
non-terminating error to the error stream, and the test still passes. In a session whose preference
is `Stop`, such as a CI step, the same test fails. See
[What a Test Takes From Its Caller](./test-execution.md#what-a-test-takes-from-its-caller).

#### Non-Terminating Errors

`Should-Throw` runs the script block with `$ErrorActionPreference` set to `Stop`. The result depends
on the source of the error:

| Source of the non-terminating error | `Should-Throw` |
| --- | --- |
| A cmdlet, such as `Get-Item` on a missing path | Passes |
| A function defined in the test file | Passes |
| A function in a module | Fails when the session preference is `Continue`, because a module does not see the preference of `Should-Throw`. Passes when the session preference is `Stop`. |
| A function in a module, called with `-ErrorAction Stop` | Passes |

`-AllowNonTerminatingError` does not help here. It runs the script block with `Continue`. A
non-terminating error then does not count, and only a terminating error passes.

For module code, follow TST-17. Merge the error stream. Then count the records. To test that the
error stops the caller on request, pass `-ErrorAction Stop` inside the script block (TST-19).

### Mocks

```powershell
Should-Invoke -CommandName Invoke-RestMethod -ModuleName ModuleName -Times 1 -Exactly
Should-NotInvoke -CommandName Remove-Item -ModuleName ModuleName
Should-Invoke -Verifiable
```

The [mocking guide](./mocking-patterns.md) covers these subjects:

- Parameter filters.
- Scopes.
- The history of the calls that a failed assertion prints.

### Command Metadata

```powershell
Get-Command -Name Get-Thing | Should-HaveParameter -ParameterName Name -Type ([string[]]) -Mandatory
Get-Command -Name Get-Thing | Should-HaveParameter -ParameterName Path -DefaultValue '.'
Get-Command -Name Get-Thing | Should-NotHaveParameter -ParameterName Force
```

### Time And Duration

```powershell
{ Get-ThingSummary -Thing $things } | Should-BeFasterThan '100ms'
{ Start-Sleep -Milliseconds 50 } | Should-BeSlowerThan '10ms'
$record.Created | Should-BeBefore ([datetime]::Now)
$record.Created | Should-BeAfter 10minutes -Ago
```

- `Should-BeFasterThan` and `Should-BeSlowerThan` measure a piped script block, or compare a piped
  `[timespan]`. Any other input is an error:
  `Expected a [scriptblock] to measure or a [timespan] to compare, but got [string] 'result'.` Pipe
  the script block, not the result of it.
- `-Expected` is mandatory. Its value is a `[timespan]` or a number with a unit: `ms`, `s`, `m`,
  `h`, `d`, `w`, or a longer form such as `'1.5hours'`.
- The failure message contains the measured time.
- `Should-BeLessThan` cannot compare a `[timespan]` with a number. It fails with
  `Could not compare`. Compare `$elapsed.TotalMilliseconds` with a number, or a `[timespan]` with a
  `[timespan]`.
- `-Ago`, `-FromNow`, and `-Now` compare with the current time. When the code under test reads the
  clock, mock `Get-Date` instead (TST-31).

### Deep Object Comparison

`Should-BeEquivalent` compares nested properties, hashtables, and collections. It prints the
differences by property. Use it for a whole response or configuration object:

```powershell
$expected = [PSCustomObject]@{
    Name = 'Jakub'
    Age = 31
    Address = [PSCustomObject]@{ City = 'Prague'; Country = 'CZ' }
    Roles = @('admin', 'user')
}

$user | Should-BeEquivalent $expected
```

By default, every property must be present on both sides. An extra property on the actual object
fails, and so does a missing one. Two options change that:

```powershell
# Properties that $expected does not have are not compared.
$user | Should-BeEquivalent ([PSCustomObject]@{ Name = 'Jakub' }) -ExcludePathsNotOnExpected

# Everything is compared except the named paths. A dot reaches a nested property.
$actual | Should-BeEquivalent $expected -ExcludePath 'Id', 'Metadata.Timestamp'
```

`Should-BeEquivalent` does not check these things:

- The order of a collection. `@(1, 2, 3) | Should-BeEquivalent @(3, 2, 1)` passes, and so does a
  property that has the same items in another order.
- The type of a value. A property with the value `1` is equivalent to one with the value `'1'`.

Compare an object with an object, and a hashtable with a hashtable. An object is not equivalent to a
hashtable that has the same keys.

## Writing Your Own

A custom assertion is a function that calls `New-ShouldAssertion`. The function gets the handling of
input, the formatting, and the failure path of the built-in assertions. Write one only when both of
these conditions are true:

- The same check occurs in several test files.
- The message of a built-in assertion cannot name what went wrong.

The [custom assertion guide](./custom-assertions.md) has the details.

## Soft Assertions

With `Should.ErrorAction = 'Continue'`, Pester records a failed assertion and the test continues.
One `It` block thus reports every failure:

```powershell
$configuration = New-PesterConfiguration
$configuration.Should.ErrorAction = 'Continue'
```

```powershell
It 'Returns the expected user' {
    $user.Name | Should-Be 'Jakub'
    $user.Age | Should-Be 31
    $user.City | Should-Be 'Prague'
}
```

To record the failure of a single assertion and continue, pass `-ErrorAction Continue` to that
assertion. When later lines depend on an assertion, such as a count before an index, keep the
default, `Stop`.

## Choosing An Assertion

- Assert the narrowest fact that shows the behavior. `Should-Be 'Active'` is better than
  `Should-NotBeNull` (TST-11).
- Before you read an element by index, assert the number of elements (TST-12).
- Use `Should-HaveType`. Do not assert `.GetType().Name` as a string (TST-13).
- Prefer one `Should-BeEquivalent -ExcludePathsNotOnExpected` to a series of assertions on
  properties. When the order matters, add assertions by index.
- Assert an error by its type or error ID (TST-15). A message that the code itself defines changes
  more often.
- Use `-Because` to record the reason for a value that is not obvious:
  `$retryCount | Should-Be 3 -Because 'the retry policy stops after three attempts'`.
