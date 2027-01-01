---
name: powershell-security-review
description: Review PowerShell code for security problems such as exposed secrets, unsafe credential handling, command or path injection, and disabled certificate checks. Use when asked for a security review or audit of PowerShell code.
---

# Security review of PowerShell code

Unless it is already loaded, read `.github/instructions/powershell-security.instructions.md` first.

## Steps

1. Find each place where data enters the code: parameters, files, environment variables, web responses,
   and pipeline input. Unless the code proves otherwise, treat each one as untrusted.
2. Follow each input to the place where the code uses it. Check these things:
   - Secrets and credentials: SEC-01 to SEC-08. When the code uses a secret vault, also check SEC-50 to
     SEC-53. Search for literals that look like passwords, tokens, keys, and connection strings. Search
     the comments, the defaults, and the test data as well.
   - A file that the code writes on purpose to keep a secret: SEC-54 and SEC-55. Do not report it under
     SEC-06.
   - Web requests that have a credential: SEC-09. Look for a request that does not pass
     `-MaximumRedirection 0`. Look also for `-FollowRelLink` and `-PreserveAuthorizationOnRedirect`.
   - Command construction: SEC-10. Look for `Invoke-Expression`, `[scriptblock]::Create()`,
     `Start-Process` with a built argument string, and strings passed to `cmd /c` or `pwsh -Command`.
   - Paths: SEC-12. Look for input that is joined into a path that the code then reads, writes, or
     deletes.
   - Queries: SEC-13.
   - Input checks: SEC-11 and SEC-16 to SEC-19.
   - Code signing, when the code signs files: SEC-30 to SEC-35.
   - Transport and privilege: SEC-14 and SEC-15.
   - Lookups and removals: STY-52 and STY-53. The section "Lookups and removals" below says what to
     look for.
3. Check what the code writes. These must not contain secrets or personal data (SEC-06):
   - Verbose, debug, warning, and error messages.
   - Log files and exported files.

   The one exception is a credential store that meets SEC-54 or SEC-55. The section "Credential stores"
   below says how to check one.
4. Run PSScriptAnalyzer. When you review a folder, pass `-Recurse` to each call, or PSScriptAnalyzer
   reads only the files directly in that folder. These rules of PSScriptAnalyzer cover part of this
   review:
   - `PSAvoidUsingPlainTextForPassword`.
   - `PSAvoidUsingConvertToSecureStringWithPlainText`.
   - `PSAvoidUsingUsernameAndPasswordParams`.
   - `PSAvoidUsingInvokeExpression`.

   A `SuppressMessageAttribute` hides a finding from that run. Thus list the suppressions with
   `Invoke-ScriptAnalyzer -Path <path> -SuppressedOnly`, and read each one that names a security
   rule. Report it in each of these cases:
   - It has no `Justification`.
   - The reason is missing, truncated, or no longer true of the code.
5. To check a finding, read the full path from the input to the place where the code uses it. A match of
   a pattern alone is not a finding. The patterns of SEC-40 find candidates. `Add-Type -TypeDefinition` is a Medium finding
   (SEC-41).

## Credential stores

Report a credential store that meets neither SEC-54 nor SEC-55. Read each condition from the code:

- The permissions that the code sets on the file before it writes the secret.
- How the code encrypts the secret, and on which platforms.
- The parameter that asks for the file.
- The help.

For SEC-55, follow each credential in the file back to the call that created its account. The call must be
in the same code. Report the file in each of these cases:

- You cannot show that call.
- Nothing in the code shows that this call runs against a test environment only. The word of the author
  is not sufficient.

## Lookups and removals

Read STY-52, its note, and STY-53 first, in `.github/instructions/powershell-style.instructions.md`.
Then look for these:

- A lookup whose error is discarded and whose result decides something. When that lookup fails, the code
  reads the result as "nothing found".
- A listing with `-Filter` or a wildcard path whose result decides something. When that listing fails,
  the code can read the result as "nothing found", also under `-ErrorAction Stop`.
- A check that covers less than the removal, such as a listing of one level before
  `Remove-Item -Recurse`.

Each of these forms discards the error:

- `-ErrorAction SilentlyContinue` or `Ignore`.
- `2>$null`.
- An `$ErrorActionPreference` of `SilentlyContinue` or `Ignore` in scope.
- A `catch` that returns an empty answer.

A result decides something in each of these cases:

- It decides what the code removes, changes, keeps, or reuses.
- It becomes a count or a state in a report.

## Report

List the findings with the most serious first. Give these things for each one:

- Its tier: Critical, High, Medium, or Low. When the tier comes from the table below, also the reason for
  it, in one sentence.
- The file and the line.
- The rule ID.
- How a person could exploit the problem, or what it exposes.
- The corrected code.

The rules give the tier of some findings: the table of patterns under SEC-40, and SEC-41. For each
other finding, take the tier from this table. The row is what a person gets from the problem. The
column is what that person needs first.

| What a person gets | Needs nothing | Needs an account | Needs access to the computer |
| --- | --- | --- | --- |
| A secret, or the execution of a command | Critical | High | Medium |
| The data of another person, or a change to that data | High | Medium | Medium |
| Information only | Medium | Low | Low |

The columns mean this:

- "Needs nothing": a person who has no credential can do it. A person on the network path and a
  reader of a public repository are such persons.
- "Needs an account": the person must first sign in, to the service that the code calls or to a
  private repository.
- "Needs access to the computer": the person must first have a session on the computer that runs
  the code, or be able to read its files.

When the problem starts with input, the column is what a person needs to supply that input.

When a finding fits two rows or two columns, use the one that gives the higher tier. In the reason,
name the row and the column.

Some findings give a person none of these things. Examples are a lookup that discards its error
(STY-52), a prompt in unattended code (SEC-05), and a missing limit (SEC-16, SEC-51). Such a finding
is Medium when the code can then remove or change data that it must keep. Otherwise, it is Low. In
the reason, say which of the two applies.

State the overall risk, which is the highest tier that you found (SEC-42). Say which inputs you traced
and which you did not.

When you find a real secret, tell the user to revoke and replace it. When it is removed from the file,
it is still in the history of the repository.

This review covers the code only. It is not a compliance assessment. Thus do not state that the code
meets any regulation or framework.
