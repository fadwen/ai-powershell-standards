# Evidence for the PowerShell style rules

This file has the measurements behind the notes in
`.github/instructions/powershell-style.instructions.md`. It contains no rules. Read it to check or
dispute a statement, or before you measure one again. No agent loads it automatically.

Each heading names the rule. "The sample" is the code under the same rule in that file.

## STY-09

This was measured with PSScriptAnalyzer 1.25.0 on PowerShell 7.6.11, PowerShell 7.7.1, and Windows
PowerShell 5.1. For a justification made of two strings joined with `+`, the analyzer wrote the
error `All the arguments of the Suppress Message Attribute should be string constants`. It also
reported the finding that the attribute was meant to suppress. One string literal that is continued
on the next line suppressed the finding, in a file with LF and in one with CRLF line endings. Its
text then has the line break and the indentation of the second line, and
`Invoke-ScriptAnalyzer -SuppressedOnly` shows it that way.

A single-quoted here-string as the justification suppressed the finding too, on the same three
versions, and its text has no indentation.

## STY-22

Measured on Windows, with strict mode off and with `Set-StrictMode -Version Latest`. Each
concatenation added one line of about 45 characters. The times are in milliseconds, as the lowest
and the highest of the two modes:

| PowerShell | Concatenations | `+=` | `StringBuilder` | `-join` |
| --- | --- | --- | --- | --- |
| 7.7.1 | 100 | 0.25 to 0.30 | 0.44 to 0.49 | 0.08 |
| 7.6.11 | 100 | 0.23 to 0.29 | 0.45 to 0.47 | 0.07 to 0.18 |
| 5.1 | 100 | 0.40 to 0.44 | 0.15 to 0.18 | 0.25 to 0.27 |
| 7.7.1 | 10,000 | 749 to 794 | 43 to 49 | 6 |
| 7.6.11 | 10,000 | 774 to 793 | 45 | 6 |
| 5.1 | 10,000 | 2,273 to 2,499 | 4 | 12 to 13 |

The cost of `+=` grows with the length of the string so far. For 10,000 concatenations of a shorter
text, in milliseconds:

| PowerShell | Characters added each time | `+=` | `StringBuilder` | `-join` |
| --- | --- | --- | --- | --- |
| 7.7.1 | 1 | 7 | 19 | 5 |
| 7.6.11 | 1 | 8 to 10 | 18 to 21 | 5 |
| 5.1 | 1 | 8 | 3 | 10 |
| 7.7.1 | 10 | 111 to 136 | 23 to 28 | 4 to 9 |
| 7.6.11 | 10 | 112 to 119 | 22 | 4 to 5 |
| 5.1 | 10 | 340 to 341 | 3 | 8 |

An earlier measurement for 10,000 had 0.8 seconds with `+=` on PowerShell 7.6 and 2.8 seconds on
Windows PowerShell 5.1. `StringBuilder` and `-join` took less than 0.1 seconds on both.

## STY-24

A composed and a decomposed `e` with an acute accent look the same and are different sequences of
characters, U+00E9 against U+0065 U+0301. Measured on PowerShell 7.6.11, PowerShell 7.7.1, and
Windows PowerShell 5.1. In this section, the results were the same with strict mode off and with
`Set-StrictMode -Version Latest`, and under the error preferences `Continue` and `Stop`:

| Comparison | The two forms of the letter | `ABC` and `abc` |
| --- | --- | --- |
| `-eq` | Equal | Equal |
| `-ceq` | Equal | Different |
| `[string]::Equals()` with `Ordinal` | Different | Different |
| `[string]::Equals()` with `OrdinalIgnoreCase` | Different | Equal |
| `-in`, `-contains`, a `switch` clause, `Compare-Object`, `Where-Object -EQ` | Equal | Equal |
| A key of `@{}` or `[ordered]@{}` | One key on 5.1, two on PowerShell 7 | One key |
| A key of a `Dictionary` or `HashSet` with `OrdinalIgnoreCase` | Two keys | One key |

The language rules also pass over characters. On all three versions, `'.ps' + [char]0xAD + '1'`,
which has a soft hyphen, was equal to `'.ps1'` for `-eq`, for `-in`, and in a `switch` clause. The
same text with a null character in that place was equal too. With a zero-width space, U+200B, it was
equal on PowerShell 7 and different on Windows PowerShell 5.1. `[string]::Equals()` with
`OrdinalIgnoreCase` answered "different" for each of the three.

`-ceq` and `-cne` pass over the same characters. Two texts of two lines, one with a soft hyphen in a
word of the second line, were equal for `-ceq` on all three versions. `[string]::Equals()` with
`Ordinal` answered "different". The sample of STY-34 thus compares the text of a file ordinally.

`-Unique` does not mean the same on every command. For `a` and `A`, `Select-Object -Unique` and
`Get-Unique` returned both, and `Sort-Object -Unique` and `Group-Object` returned one, on all three
versions. `Sort-Object -Unique` returned the one that came first in the input on PowerShell 7, and
the one that came last on Windows PowerShell 5.1. That was so for `a`, `A` and for `A`, `a`.

The cache of MOD-21 was in a `@{}`. On Windows PowerShell 5.1, a key with a soft hyphen in it
received the result that was cached for the key without one. On PowerShell 7.6.11, it received its
own result. `Get-PagedResponse` (SEC-09) compares the host of a next link with an ordinal
comparison, and requests no link whose host differs in any character. No host was found there that
`-eq` takes for the first one and that leads elsewhere. For a host with a soft hyphen in it,
`[uri].IdnHost`, the name that is resolved, is the first host.

## STY-32

This was measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1, with the
folders `a[1]` and `a1` side by side:

- `New-Item -Path <base>\a[1] -Name 'named.txt'` created the file in `a1`.
- `New-Item -Path (Join-Path -Path <base>\a[1] -ChildPath 'joined.txt')` created it in `a[1]`.

A new folder `sub[2]` that was made the second way kept its name. With `-Name`, the path is a
pattern. Without the folder `a1`, the pattern matches nothing, which is the commoner case. The call
with `-Name` and `-ErrorAction Stop` then did these things, on the same three versions:

- It returned nothing.
- It raised no error.
- It left `$?` as `$true`.
- It created no file.

Each result was the same with and without strict mode.

## STY-40

A loop added the numbers from 1 up to a limit to an array with `+=`, and to a `List[int]` with
`Add()`. It ran with strict mode off, with `Set-StrictMode -Version Latest`, and inside functions.
Each time is the median of three repetitions, in milliseconds. The table has the lowest and the
highest median of these runs:

| PowerShell | Elements | `+=` | `List.Add()` |
| --- | --- | --- | --- |
| 7.7.1 | 1,000 | 1 to 4 | 7 to 15 |
| 7.6.11 | 1,000 | 1 to 2 | 7 |
| 5.1 | 1,000 | 12 to 16 | Up to 1 |
| 7.7.1 | 10,000 | 38 to 45 | 74 to 77 |
| 7.6.11 | 10,000 | 38 to 54 | 70 to 75 |
| 5.1 | 10,000 | 1,392 to 1,512 | Up to 1 |
| 7.7.1 | 40,000 | 895 to 976 | 284 to 307 |
| 7.6.11 | 40,000 | 953 to 1,042 | 281 to 289 |
| 5.1 | 40,000 | 29,929 to 36,136 | 2 |

Assigning the output of the loop for 40,000 elements had a median of less than 8 milliseconds inside a
function. One run at the top level of a script took up to 36 milliseconds. The cost of `+=` grows
faster than the number of elements on each version. An earlier measurement had `+=` more than ten times
slower than `List.Add()` for 40,000 elements on PowerShell 7.6. The reason for the difference was not
determined.

## STY-42

Measured on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1, where A is
`@($json | ConvertFrom-Json).Count` and B is `@(($json | ConvertFrom-Json)).Count`:

| JSON text | A on PowerShell 7 | A on 5.1 | B on PowerShell 7 | B on 5.1 |
| --- | --- | --- | --- | --- |
| `[1,2]` | 2 | 1 | 2 | 2 |
| `[]` | 0 | 1 | 0 | 0 |
| `[7]` | 1 | 1 | 1 | 1 |
| `{"a":1}` | 1 | 1 | 1 | 1 |
| `[[1,2]]` | 1 | 1 | 2 | 1 |
| `[[]]` | 1 | 1 | 0 | 1 |
| `[[1,2],[3]]` | 2 | 1 | 2 | 2 |

With `@()` alone, code that runs on 5.1 counts one item for every array and pipes the array on as
one object. The inner parentheses of B repair that, and break another shape. On PowerShell 7, an
array whose one element is an array is counted by the elements of that element. A list of rows with
one row is such an array, and is counted by the elements of that row. Assigning the result to a
variable and wrapping the variable gave the counts of B. Neither form counts every shape on both
versions.

The sample gave these results on all three versions:

- `$isList` was true for each of the six arrays above and false for the object.
- `$parsed.Count` was the number of elements of each array: 2, 0, 1, 1, 1, and 2.
- `foreach ($element in $parsed)` ran once for each element and once for the object.

The counts and the results of the sample were the same with and without strict mode, and under the
error preferences `Continue` and `Stop`.

## STY-44, STY-45

This was measured with 200,000 objects in memory, on PowerShell 7.6 and on Windows PowerShell 5.1:

- A `foreach` statement with `if` filtered them in 0.2 and 0.3 seconds.
- `Where-Object` in its comparison form filtered them in 1.1 and 2.0 seconds.
- `Where-Object` with a script block filtered them in 1.7 and 3.0 seconds.

A pipeline of `Where-Object` and `ForEach-Object` took 2.5 and 3.6 seconds where one `foreach`
statement took 0.3 on both.

A later measurement on PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1 had shorter
times and the same order. It ran with strict mode off and with `Set-StrictMode -Version Latest`, and
each time is the median of three repetitions. The `foreach` statement took less than 0.05 seconds on
each version. The comparison form took 0.34 to 1.08 seconds, and the script block 0.39 to 1.54
seconds. The pipeline took 0.50 to 2.03 seconds where one `foreach` statement took less than 0.06.

## STY-50

Measured on Windows, with strict mode off and with `Set-StrictMode -Version Latest`. The code
created 20,000 `StringBuilder` objects. The times are in milliseconds:

| PowerShell | `New-Object` | `::new()` |
| --- | --- | --- |
| 7.7.1 | 189 to 193 | 26 to 28 |
| 7.6.11 | 170 to 178 | 26 to 27 |
| 5.1 | 557 to 623 | 2 |

For 20,000 `PSCredential` objects, whose constructor does more work:

| PowerShell | `New-Object` | `::new()` |
| --- | --- | --- |
| 7.7.1 | 186 to 204 | 79 to 80 |
| 7.6.11 | 178 to 180 | 79 to 82 |
| 5.1 | 573 to 578 | 6 |

An earlier measurement had 0.36 seconds against 0.07 on PowerShell 7.6, and 2.1 seconds against 0.01
on Windows PowerShell 5.1.

## STY-52

This was measured on Windows with PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1.
With `-ErrorAction SilentlyContinue`, `Get-ChildItem` returned nothing for a folder that does not
exist. It also returned nothing for a folder that contains a file and that the user may not read. No
error was shown for either.

The other ways of discarding the error gave the same two empty answers on the three versions:

- `-ErrorAction Ignore`.
- `2>$null` on the call, under the error preference `Continue`.
- `$ErrorActionPreference = 'SilentlyContinue'` in the scope of the call.

Under the error preference `Stop`, `2>$null` hides nothing. The call raised the same errors as with
`-ErrorAction Stop`. GitHub Actions sets that preference for a `pwsh` step, and a script that follows
ERR-01 sets it too. The same call in a session that continues on errors gives the empty answer.

A `catch` that returns nothing for every failure does the same by its construction. With
`-ErrorAction Stop` the first folder raised an `ItemNotFoundException` and the second an
`UnauthorizedAccessException`, so the three outcomes can be told apart.

This was measured for `[int]'x'` and for `ConvertFrom-Json` on incomplete JSON. The exception type
and the error ID were the same on PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell 5.1.
The message of each differed between Windows PowerShell and PowerShell 7. With a German UI culture,
PowerShell 7.6.11 wrote the message of the cast in German.

The sample was run on the same three versions. It did these things:

- It removed a folder that contained only its own file and its own subfolder.
- It kept a folder that contained another file.
- It kept a folder whose own subfolder contained another file.
- It kept the unreadable folder and a folder with an unreadable subfolder, and wrote one error for
  each.
- It wrote no error for the missing folder.
- It kept a folder that contained a file whose name differs from the name of its own file by a soft
  hyphen.

With `-notin` in place of the set, that folder was removed on all three versions (STY-24). The paths
of what the code made were given as a set, as an array, and as one string, with the same results.
With `.Contains()` called on what the caller has, one string is searched for the name. A folder
that had only `other.txt` was then removed for the string `another.txt`. A folder path that ended
in `\` or in `/` gave the same result as one without it.

This was measured on Windows with the same three versions, for the folder that the user may not
read. A wildcard in the path, as in `Get-ChildItem -Path <folder>/*.md -ErrorAction Stop`, returned
nothing and raised no error on all three. `-LiteralPath <folder> -Filter '*.md'` did the same on
PowerShell 7 unless `-Recurse` was passed, and raised an `UnauthorizedAccessException` on Windows
PowerShell 5.1.

Each result of this section was the same with and without strict mode. Except for `2>$null`, each was
also the same under the error preferences `Continue` and `Stop`.
