# Evidence for the PowerShell security rules

This file has the measurements behind the notes in
`.github/instructions/powershell-security.instructions.md`. It contains no rules. Read it to check
or dispute a statement, or before you measure one again. No agent loads it automatically.

Each heading names the rule. "The sample" is the code under the same rule in that file.

Unless a paragraph says otherwise, a measurement ran on Windows with PowerShell 7.6.11, PowerShell
7.7.1, and Windows PowerShell 5.1. Each of those ran with strict mode off and with
`Set-StrictMode -Version Latest`, and the two modes gave the same results. The error preference was
`Continue` where a paragraph does not name another one.

## SEC-09

The measurements used a local server that answers as two hosts and records the headers of each
request.

The table of the note was measured with `Invoke-RestMethod` for the rows of `-FollowRelLink`, on
PowerShell 7.6.11 and 7.7.1. The row for a redirect was measured with `Invoke-WebRequest` on all
three versions. The table names PowerShell 7.6.5 as the release that changed the first row. These
runs did not include that release.

A redirect to an address that needs the credential ended with an error, because the second request
had no `Authorization` header. That request went to the same host.

The calls with `-Credential` and `-UseDefaultCredentials` used an `http://` address. PowerShell 7
refuses such a call before it sends a request, with the error
`WebCmdletAllowUnencryptedAuthenticationRequiredException`. On PowerShell 7 the calls therefore
passed `-AllowUnencryptedAuthentication`.

A credential passed as `-Credential` alone was not sent to the other host, and that request ended
with an error. With `-UseDefaultCredentials`, the versions differ. The other host asked for Windows
authentication:

- PowerShell 7 did not answer and ended with an error.
- Windows PowerShell 5.1 began to authenticate there as the current user. The test server ended that
  exchange after its first message. When the other host did not ask, it sent no `Authorization`
  header there.

With `-MaximumRedirection 0`, no request reached the address that the redirect named, on all three
versions:

| PowerShell | Call | Result |
| --- | --- | --- |
| 7 | `-MaximumRedirection 0` | A terminating error, whose exception carries the reply with the address in `Response.Headers.Location` |
| 7 | The same with `-SkipHttpErrorCheck` | The reply, with the address in `Headers['Location']`, and the non-terminating error `MaximumRedirectExceeded` |
| 5.1 | `-MaximumRedirection 0` | The same as in the second row |
| 7 and 5.1 | The calls of the second and the third row with `-ErrorAction Stop` | The error, without the address |

The function of the sample ran against the same server. Three pages arrived with the credential on
each. The link was absolute or relative, stood among other relations, or came in a header named
`link`.

Each of these ended the function with an error and without a further request:

- A next link on another host, with the error `NextPageOnAnotherHost`.
- A next link back to the first page, from the first page or from the second, with the error
  `NextPageAlreadyRequested`.
- A redirect at the first page or at a later one, with the error `PageRedirected`.

For a body with the content type `application/vnd.api+json`, `Invoke-WebRequest` returned bytes, and
the function returned text.

The function ran on PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1. It reported the
redirect as `PageRedirected` on all three versions, where the errors of the cmdlet differ.

## SEC-12

The function returned `$false` for `..\secret.txt` and for an absolute path outside the root. It
did the same for a file in a sibling folder whose name starts with the name of the root. This was
measured on Windows with PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1.

The next measurement used a junction inside the root that points to a folder outside it. The
comparison alone answered that `<junction>\a.txt` is inside the root. A file written to that path
was created in the other folder.

With the loop, the function answered this:

| Path | Answer |
| --- | --- |
| Through that junction | `$false` |
| Through a junction one folder further down | `$false` |
| Through a junction whose target no longer exists | `$false` |
| In a folder that exists | `$true` |
| Where nothing exists yet | `$true` |
| In a folder that exists, with a root that is reached through a junction | `$true` |

A symbolic link to a file could not be made on the test computer. The tests of the standards
repository make one where the runner allows it, and a symbolic link to a folder on Linux and macOS.

The next measurement was for paths that the function cannot look at. One was a junction whose
attributes the caller may not read, in a folder that the caller may not list. The other was a path
that has a null character. For each, the function answered `$false` and wrote one error, and with
`-ErrorAction SilentlyContinue` it answered `$false` alone. To a caller that made the call inside
`try`, the function without the outer `try` gave no answer. The `catch` of the caller received the
error.

The guard was measured with the denied junction and a file behind it. The caller had no `try`. It
made the call in `if (-not (Test-PathInRoot ...)) { return }` and then read the file. Three forms of
the function were compared:

- A: the sample, which answers `$false` and writes the error.
- B: the sample without the outer `try`.
- C: the sample with a terminating error in place of the written one.

| The caller | A | B | C |
| --- | --- | --- | --- |
| Preference `Continue`, or `-ErrorAction SilentlyContinue` on the call | Refused | Read the file, because the answer was `$true` | Read the file, without an answer |
| `-ErrorAction Stop` on the call | Ended with exit code 1 | Read the file, without an answer | Read the file, without an answer |
| `$ErrorActionPreference = 'Stop'` in the script, with the function dot-sourced into it | Ended with exit code 1 | Ended with exit code 1 | Ended with exit code 1 |
| The same, with the function in a module and the script in the global scope, as `-File` starts it | Ended with exit code 1 | Ended with exit code 1 | Ended with exit code 1 |
| The same, with the function in a module and the script in a scope of its own | Refused | Read the file, because the answer was `$true` | Ended with exit code 1 |

A caller that ended read nothing. The first two rows were the same for a function that was
dot-sourced and for one in a module.

In the first two rows, form C read a file behind a junction that the function could not look at.
`-ErrorAction Stop` on the call did not prevent that. Only the preference `Stop` in the script did.
With form A, the caller refused, or the script ended and read nothing.

For the root of a drive, the root was a drive made by `subst`, with the process directory below it.
The function returned `$false` for the junction and `$true` for a folder beside it. The root was
written with its separator, as in `R:\`.

The walk of the sample starts at the root as it was resolved, with its separator. On Windows
PowerShell 5.1, `[System.IO.Path]::Combine('R:', 'out')` is `R:out`, a path relative to the current
directory of that drive. A walk that starts at `R:` thus looks at the wrong folder.

Without the check of the root, the function resolved another folder than the caller meant for the
roots `.`, `C:`, and `\`. It answered `$true` for a path through a junction in the folder of the
caller. A root written as `R:`, for a drive made by `subst`, is a relative path. Without the check,
the function took the process directory as the root. It answered `$true` for the name of the
junction, because nothing of that name exists there. `[System.IO.Path]::IsPathRooted()` returned
`$true` for `C:` and for `\`, so that method does not make the check.

With the check, the function answered `$false` for each of these roots: `.`, a folder name, `C:`,
`C:folder`, and `\`. For each, it wrote one error with the ID `RootNotFullPath`. It answered as
before for a full path, for the root of a drive written `C:\`, and for a UNC path. This was measured
on Windows with PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1.

A child path that starts at a drive or at a single separator, and is not a full path, was measured
with a full root. The process directory was the root, and the PowerShell location was a folder
beside it. Without the check of the child path, the function answered `$true` for `C:a.txt` and for
`C:reports\a.txt`, with no error. `GetUnresolvedProviderPathFromPSPath()` gave those paths in the
folder of the location, where a cmdlet reads them.

With the check, the function answered this, on the three versions:

| `-ChildPath` | Answer | Error |
| --- | --- | --- |
| `C:a.txt`, `C:reports\a.txt`, `\reports\a.txt`, `/reports/a.txt` | `$false` | `ChildPathNotFullPath` |
| `reports\a.txt` | `$true` | None |
| The full path of `reports\a.txt` in the root | `$true` | None |
| The full path of a file in the folder beside the root | `$false` | None |

The answers without the check are from the sample before it had the check. The table is from the
sample as it is.

For a file inside the root that is a hard link to a file outside it, the function returned `$true`.
A write to that path changed the content of the other file.

## SEC-16

On Windows, a path of 40,000 characters failed with an error when `Get-Content` read it and when
`Set-Content` wrote it.

## SEC-17

`dir.`, and `file.txt` with a space after it, contain no character of `GetInvalidFileNameChars()`.
`[System.IO.Path]::GetFullPath()` returned the paths of `dir` and `file.txt` for them. For `NUL`
under a folder it returned the device `\\.\NUL`. `a:b` contains an invalid character on Windows.

Microsoft's page "Naming Files, Paths, and Namespaces" lists `COM` and `LPT` with a superscript one,
two, or three among the reserved names. It says that Windows reads the superscript digits as digits.
That was not measured. On the test computer, Windows 11, `GetFullPath()` returned an ordinary path
for them, for `COM1`, and for `NUL.txt`, and the device path only for `NUL`.

## SEC-32

The sample ran with stand-ins for the configuration, the certificate, the scan, and the signing
command. No file was signed with it.

The run had six files. The sample returned an object for the two that had an approved extension, a
low risk, and a valid signature. It wrote one error for each of these files:

- A `.txt` file.
- A file with a high risk.
- A file whose signature had the status `UnknownError`.
- A file that did not exist.

Without a configuration or a certificate, the sample ended with a terminating error.

## SEC-54

A file made with `Set-Content` alone under the user profile inherited three entries, for `SYSTEM`,
for `Administrators`, and for the user. The function left one entry, for the current user, on a new
file and on a file that was already there. The content of that file stayed as it was.
`Export-Clixml`, `Set-Content`, and `[System.IO.File]::WriteAllText()` into the file afterwards kept
the one entry.

The file that `Export-Clixml` wrote for a `PSCredential` had neither the password nor its encoding,
and `Import-Clixml` by the same user returned it.

On Linux and macOS, the function was measured with PowerShell 7.6. A file made with `Set-Content`
alone was open to more than the current user. The function left the mode `600`, and the three
writers kept it. The file that `Export-Clixml` wrote had the password as the hexadecimal digits of
its UTF-16 characters. Microsoft's help for the cmdlet says so as well.

The tests of the function in the standards repository repeat these measurements on each system.
Strict mode was not compared there.
