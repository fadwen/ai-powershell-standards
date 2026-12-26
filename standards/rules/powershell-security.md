# PowerShell security: secrets, credentials, input, execution

These rules apply to every `.ps1` and `.psm1` file.

## Rules

### Secrets and credentials

- **SEC-01** Secrets MUST NOT appear in source: no passwords, tokens, keys, or connection strings in
  code, parameter defaults, comments, or example values.
- **SEC-02** Get a secret at run time from the caller or from a secret store. Use one of these:

  - A `[PSCredential]` parameter.
  - `Get-Secret` from Microsoft.PowerShell.SecretManagement.
  - A secret that the CI system injects.
- **SEC-03** Accept a credential as a `[PSCredential]` parameter that has the
  `[System.Management.Automation.Credential()]` attribute. Code MUST NOT accept a password as a
  `[string]` parameter.
- **SEC-04** Code MUST NOT apply `ConvertTo-SecureString -AsPlainText` to a literal or to a value
  that is stored in source.
- **SEC-05** A function or an unattended script MUST NOT fall back to an interactive prompt
  (`Get-Credential`, `Read-Host`) when a credential or value is missing. It fails with an error that
  names what is missing.
- **SEC-06** Code MUST NOT write secrets or personal data to any stream, log, error message, or
  file. This includes a dump of `$PSBoundParameters` or of a whole input object. A file that exists
  to hold a secret is a credential store (SEC-54, SEC-55).
- **SEC-07** Code MUST NOT decrypt a `SecureString` to plain text unless it is absolutely necessary.
  When it is, decrypt only during the method call that needs the value:
  `$connection.SetCredential($Credential.GetNetworkCredential())`.
- **SEC-08** Hold sensitive data in a `SecureString`. A script that a person runs interactively
  reads it with `Read-Host -AsSecureString`. A function or an unattended script does not prompt
  (SEC-05).
- **SEC-09** A web request that has a credential MUST pass `-MaximumRedirection 0`, so that a
  redirect is an error. The request MUST NOT follow the pages of a reply with `-FollowRelLink`.
  Follow a redirect or a link in the function. Send the credential again only when the address has
  the scheme, host, and port of the first request.

### Input and execution

- **SEC-10** Code MUST NOT build a command from strings: no `Invoke-Expression`, and no
  `[scriptblock]::Create()` on text that includes input. Pass arguments with splatting, or as an
  array for a native executable.
- **SEC-11** Treat input from outside the script as untrusted. Validate it at every entry point.
  Constrain it at the parameter with an allow-list (`ValidateSet`, or an anchored
  `ValidatePattern`). Do not remove bad characters instead. When an allow-list cannot constrain
  data, sanitize the data before it reaches a path, a command, or a query (SEC-10, SEC-12, SEC-13).

  This rule, SEC-18, and SEC-19 cover input that the code puts into a command, a query, or a path
  that it builds. The exception is a command line that the caller gives to be run as it is, such as
  an install command under test. The case that the exception covers is the whole value as the
  command of `cmd.exe /c` or `powershell.exe -Command`. The exception applies when all of these are
  true:

  - The command line runs with the caller's own rights and never across a privilege boundary.
  - The help says that the value is run as a command.
  - The code does not put the command line into PowerShell that the code itself builds (SEC-10).

  When the exception applies, pass the command line whole to the program, without a token check or
  sanitizing.
- **SEC-12** Before you use a path that comes from input, resolve it to a full path. Make sure that
  the path stays inside the folder that it is allowed in. A symbolic link or a junction below that
  folder can lead out of it. Refuse a path that passes through one.
- **SEC-13** Send values to SQL, LDAP, and similar query languages as parameters. Code MUST NOT
  concatenate or interpolate input into query text.
- **SEC-14** Code MUST NOT disable TLS certificate validation. This includes `-SkipCertificateCheck`
  and a validation callback that always succeeds.
- **SEC-15** Access controls MUST follow the principle of least privilege. Code MUST NOT change the
  execution policy or require elevation that the task does not need. Declare a real need for
  elevation with `#requires -RunAsAdministrator`.
- **SEC-16** Limit the length of text input such as a name, an ID, or an address. Code MUST reject a
  value longer than 1000 characters. The limit does not apply to a path: the platform sets its own
  maximum, and a file-system command fails on a path longer than that.
- **SEC-17** When a file name from input contains a character of
  `[System.IO.Path]::GetInvalidFileNameChars()`, reject it. Also reject a name that ends in a period
  or a space. Do the same for a name that Windows reserves for a device, such as `NUL` or `COM1`.
- **SEC-18** Reject input that contains a common injection token. The tokens are `;`, `&`, `|`, `<`,
  `>`, a backtick, `$(`, `Invoke-`, `iex`, `Remove-`, and `Format-`. An allow-list (SEC-11) that
  accepts none of them already makes this check. The check never replaces SEC-10. SEC-11 says which
  input the check covers.
- **SEC-19** Some input, such as a line of a file or a field of a reply, does not arrive through a
  parameter. Before code uses such input, it MUST validate the input in the function body, with one
  helper function that applies these checks. SEC-11 says which input the checks cover.

### Security assessment

- **SEC-20** Choose the security controls for code by the classification of what it handles:
  Public, Internal, Confidential, Restricted, or Top Secret.
- **SEC-21** Identify the threats to the code with the STRIDE model. Mitigate each threat that
  applies.

### Code signing

- **SEC-30** Sign only files that exist and have an approved extension: `.ps1`, `.psm1`, `.psd1`,
  or `.ps1xml`.
- **SEC-31** Before you sign, check that the signing certificate exists at
  `Cert:\CurrentUser\My\<thumbprint>`. When it does not, fail.
- **SEC-32** Sign with `Set-AuthenticodeSignature`. Pass the certificate with `-Certificate` and a
  timestamp server with `-TimestampServer`.
- **SEC-33** Count a file as signed only when the signature that is returned has the status `Valid`.
- **SEC-34** Before you sign a file, run a security scan on it. You MUST NOT sign a file for which
  the scan has a Critical or High finding.
- **SEC-35** Take the certificate and the timestamp server from the code-signing configuration of
  the environment. When the environment has none, fail.

### Security scan

- **SEC-40** Scan source for credential leaks and injection risks with the patterns in the notes. A
  match is a candidate to read, not yet a finding.
- **SEC-41** Flag `Add-Type -TypeDefinition`, which compiles a type at run time, as a Medium risk.
- **SEC-42** Give each finding a risk tier: Critical, High, Medium, or Low. Report the highest tier
  that was found as the overall risk.

### Secret vault

- **SEC-50** Call `Get-Secret` with an explicit `-Vault`, and with `-AsPlainText:$false` or without
  `-AsPlainText`.
- **SEC-51** Rate-limit the retrieval of a credential to prevent brute force. Count the attempts for
  its name in the last hour. When the limit is exceeded, refuse the retrieval.
- **SEC-52** Before you store a credential, validate its strength against the security level that it
  is stored for. The levels are `Low`, `Medium`, `High`, and `Critical`. You MUST NOT store a
  credential that fails.
- **SEC-53** Store a credential with `Set-Secret` in a named vault. Record with `-Metadata` who
  stored it, when, and at which security level.
- **SEC-54** Code that keeps a secret for later use MUST store it in one of these places:

  - A secret vault (SEC-53).
  - A file that holds the secret encrypted, and that only the current user has access to. Set the
    permissions before you write the secret.

  The help of the command says what the command stores and where.
- **SEC-55** Code MAY write a credential as plain text for a person to read only when all of these
  conditions are true:

  - The code itself created the account, in a test environment.
  - The caller asks for the file with a parameter.
  - Only the current user has access to the file. Set the permissions before you write the
    credential.
  - The help says what the file contains.

  When the code did not create the account, it MUST NOT write the credential as plain text.

## Notes and examples

The full measurements for SEC-09, SEC-12, SEC-16, SEC-17, SEC-32, and SEC-54 are in
`.github/instructions/powershell-evidence/powershell-security.md`. Read that file to check or
dispute a statement. You do not need it to apply a rule.

**SEC-03.** The attribute lets a caller pass either a `PSCredential` or a user name, and the default
keeps the parameter optional:

```powershell
param(
    [Parameter()]
    [System.Management.Automation.PSCredential]
    [System.Management.Automation.Credential()]
    $Credential = [System.Management.Automation.PSCredential]::Empty
)
```

**SEC-04.** A value, such as a secret that the CI system injects (SEC-02), can arrive at run time.
Convert the value. Then wrap it in a credential like this:

```powershell
$securePassword = ConvertTo-SecureString -String $env:REPORTING_API_PASSWORD -AsPlainText -Force
$credential = [PSCredential]::new($userName, $securePassword)
```

**SEC-02, SEC-05, SEC-50.** Name the vault. When the secret is not available, fail clearly. Without
`-Vault`, `Get-Secret` searches every registered vault. `-AsPlainText:$false` states that a string
secret stays a `SecureString`:

```powershell
try {
    $apiCredential = Get-Secret -Name 'ReportingApi' -Vault $VaultName -AsPlainText:$false -ErrorAction Stop
} catch {
    $PSCmdlet.ThrowTerminatingError($_)
}
```

SEC-05 covers functions and unattended scripts. When the vault has no entry, a script that a person
runs at a console can prompt instead, after a warning:

```powershell
Write-Warning 'Credential not found in secure vault. Interactive prompt required.'
$credential = Get-Credential -Message "Enter credentials for: $Name"
```

**SEC-06.** Log that a value is present, not the value:

```powershell
# Compliant
Write-Verbose "Using API token: $(-not [string]::IsNullOrEmpty($ApiToken))"

# Non-compliant
Write-Verbose "Using API token $ApiToken"
Write-Debug ($PSBoundParameters | ConvertTo-Json)
```

When you write named values to a message, omit each value whose name matches
`(password|secret|key|token|credential)`:

```powershell
$safeContext = @{}
foreach ($key in $context.Keys) {
    if ($key -notmatch '(password|secret|key|token|credential)') {
        $safeContext[$key] = $context[$key]
    }
}
```

**SEC-09.** On PowerShell 7.6.11 and 7.7.1, the request that follows has this:

| Where the request goes | `Authorization` header | A key in another header, such as `X-Api-Key` |
| --- | --- | --- |
| A link followed by `-FollowRelLink` | Not sent, since PowerShell 7.6.5 | Sent, to another host as well |
| The same with `-PreserveAuthorizationOnRedirect` | Sent, to another host as well | Sent, to another host as well |
| The target of a redirect | Not sent | Sent, to another host as well |

With `-FollowRelLink` alone, the cmdlet requests every page after the first as an anonymous caller.
The service refuses, or it answers with only what an anonymous caller can see, and then no error
appears. With `-PreserveAuthorizationOnRedirect`, the credential goes wherever a reply points.
Windows PowerShell 5.1 has no `-FollowRelLink`, and it treats a redirect as the last row says.

A redirect does the same to any request, paged or not. The cmdlet follows it without the
`Authorization` header, to the same host as well. Where the address needs the credential, the caller
gets an error. Where it does not, the caller gets the answer for an anonymous caller, with no error.
A key in another header goes with the redirect to any host.

With `-UseDefaultCredentials`, Windows PowerShell 5.1 began to authenticate as the current user at
another host that asked for Windows authentication. PowerShell 7 did not. A credential that was
passed as `-Credential` alone did not go to the other host.

With `-MaximumRedirection 0`, no request reaches the address that the redirect names, on all three
versions. PowerShell 7 raises the refused redirect as an error. Its exception has the reply, with
the address in `Response.Headers.Location`. Windows PowerShell 5.1, and PowerShell 7 with
`-SkipHttpErrorCheck`, return the reply, with the address in `Headers['Location']`. They also write
a non-terminating error, so `-ErrorAction Stop` loses the address.

Some services redirect by design, such as a download that answers with a signed address on another
host. Follow such a redirect in the function (SEC-09). The credential goes with it only to the
scheme, host, and port of the first request.

The function below follows the links itself and refuses every redirect. `$Request` has the
parameters of `Invoke-WebRequest`, the credential among them. The function and its tests are files
in the standards repository, under `standards/examples`:

<!-- include: standards/examples/Get-PagedResponse.ps1 -->

The function ran on PowerShell 7.7.1, PowerShell 7.6.11, and Windows PowerShell 5.1. It reports the
redirect as `PageRedirected` on all three versions, where the errors of the cmdlet differ. A body
with the content type `application/vnd.api+json` arrives as text, where `Invoke-WebRequest` returns
bytes.

**SEC-10.** Arguments that are passed as an array reach a native executable as separate arguments,
so input cannot add switches or commands:

```powershell
# Compliant
$gitArguments = @('clone', '--depth', '1', '--', $RepositoryUrl, $destinationPath)
& git @gitArguments

# Non-compliant
Invoke-Expression "git clone --depth 1 $RepositoryUrl $destinationPath"
```

**SEC-11, SEC-16, SEC-17.** Anchor a pattern at both ends. Otherwise, a match anywhere in the value
passes:

```powershell
param(
    # Accepts a fully qualified name. For one label of at most 63 characters, without dots,
    # use '^[A-Za-z0-9][A-Za-z0-9-]{0,62}$'.
    [Parameter(Mandatory)]
    [ValidatePattern('^[a-zA-Z0-9\-\.]+$')]
    [string]$ComputerName,

    [Parameter(Mandatory)]
    [ValidateLength(1, 1000)]
    [ValidateScript({
            $_.IndexOfAny([System.IO.Path]::GetInvalidFileNameChars()) -lt 0 -and
            $_ -notmatch '[. ]$' -and
            $_ -notmatch '^(CON|PRN|AUX|NUL|COM[1-9\u00B9\u00B2\u00B3]|LPT[1-9\u00B9\u00B2\u00B3])(\.|$)'
        })]
    [string]$FileName
)
```

**SEC-17.** The character check does not see what Windows does with a name afterwards. On Windows,
`dir.`, and `file.txt` with a space after it, contain no invalid character.
`[System.IO.Path]::GetFullPath()` returns the paths of `dir` and `file.txt` for them, so two names
address one item. `NUL` under a folder resolves to the device `\\.\NUL`, outside every folder.

On Windows, the character check refuses a name with a colon, which would address an alternate data
stream. The pattern refuses the device names with an extension as well, as in `NUL.txt`, which older
versions of Windows also read as the device. It also refuses `COM` and `LPT` followed by a
superscript one, two, or three. The sample writes them `\u00B9`, `\u00B2`, and `\u00B3` so that the
source stays ASCII (STY-06). Microsoft lists those among the reserved names.

On Linux and macOS, a trailing period, a trailing space, and a device name are ordinary names. The
sample refuses them there too, so that a file that it names can be copied to Windows. The character
check does not go that far. `GetInvalidFileNameChars()`, which SEC-17 names, returns the list of the
platform that the code runs on, and `a:b` is refused on Windows only. A project that writes names on
Linux for use on Windows checks the characters against a list of its own.

A path parameter has no length limit (SEC-16). On Windows, a path of 40,000 characters fails with an
error when a command reads or writes it.

**SEC-11.** The exception for a command line that is run as it is depends on its rights: the user
who supplies it could run it themselves. A service, a scheduled task, or an endpoint that runs a
value from another account crosses a privilege boundary. The rules apply in full there.

**SEC-18, SEC-19.** One helper applies the checks to input that has no parameter. `-like` cannot
make the token check. In a wildcard pattern, a backtick escapes the next character. The pattern for
a backtick thus finds an asterisk and misses a backtick.

```powershell
function Protect-UserInput {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$InputString,

        [Parameter()]
        [ValidateSet('General', 'ComputerName', 'FileName', 'EmailAddress')]
        [string]$InputType = 'General'
    )

    $injectionTokens = @(';', '&', '|', '<', '>', '`', '$(', 'Invoke-', 'iex', 'Remove-', 'Format-')
    $invalidFileNameChars = [System.IO.Path]::GetInvalidFileNameChars()
    $reservedName = '^(CON|PRN|AUX|NUL|COM[1-9\u00B9\u00B2\u00B3]|LPT[1-9\u00B9\u00B2\u00B3])(\.|$)'
    $isUnsafeFileName = ($InputString.IndexOfAny($invalidFileNameChars) -ge 0 -or
        $InputString -match '[. ]$' -or $InputString -match $reservedName)
    $problem = $null
    if ($InputString.Length -gt 1000) {
        $problem = 'Input exceeds maximum length of 1000 characters.'
    } elseif ($InputType -eq 'ComputerName' -and $InputString -notmatch '^[a-zA-Z0-9\-\.]+$') {
        $problem = 'Invalid computer name format.'
    } elseif ($InputType -eq 'FileName' -and $isUnsafeFileName) {
        $problem = 'Invalid file name.'
    } elseif ($InputType -eq 'EmailAddress' -and
        $InputString -notmatch '^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$') {
        $problem = 'Invalid email address format.'
    } else {
        foreach ($token in $injectionTokens) {
            if ($InputString.IndexOf($token, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
                $problem = "Input contains potentially dangerous pattern: $token"
                break
            }
        }
    }

    if ($null -ne $problem) {
        $exception = [System.ArgumentException]::new($problem)
        $category = [System.Management.Automation.ErrorCategory]::InvalidArgument
        $errorRecord = [System.Management.Automation.ErrorRecord]::new(
            $exception, 'InputRejected', $category, $null)
        $PSCmdlet.ThrowTerminatingError($errorRecord)
    }

    $InputString.Trim()
}
```

The error does not contain the rejected value (SEC-06). Check a path as SEC-12 says.

**SEC-12.** A check for `..` in a path that is already resolved shows nothing, because a resolved
path never contains it. Compare the resolved path with the resolved root instead. Then look at each
part of the path that exists:

```powershell
function Test-PathInRoot {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Root,

        [Parameter(Mandatory)]
        [string]$ChildPath
    )

    $isInside = $false
    try {
        $separator = [System.IO.Path]::DirectorySeparatorChar
        $rootFull = [System.IO.Path]::GetFullPath($Root).TrimEnd($separator) + $separator
        $candidate = [System.IO.Path]::GetFullPath([System.IO.Path]::Combine($rootFull, $ChildPath))
        $comparison = if ($separator -eq '\') {
            [System.StringComparison]::OrdinalIgnoreCase
        } else {
            [System.StringComparison]::Ordinal
        }

        $isInside = $candidate.StartsWith($rootFull, $comparison)
        $segments = @()
        if ($isInside) {
            $segments = $candidate.Substring($rootFull.Length).Split(
                $separator, [System.StringSplitOptions]::RemoveEmptyEntries)
        }

        # A symbolic link or a junction below the root can lead out of it, and the text of the
        # path does not show that. Each part of the path that exists is therefore refused when it
        # is one. The walk starts at the root with its separator, so that a drive root stays one.
        $current = $rootFull
        foreach ($segment in $segments) {
            $current = [System.IO.Path]::Combine($current, $segment)
            try {
                $attributes = [System.IO.File]::GetAttributes($current)
            } catch [System.IO.FileNotFoundException], [System.IO.DirectoryNotFoundException] {
                # Nothing is at this part of the path yet, so nothing below it can be a link.
                break
            }

            if ($attributes -band [System.IO.FileAttributes]::ReparsePoint) {
                $isInside = $false
                break
            }
        }
    } catch {
        # A path that cannot be resolved, or a part of it that cannot be read, is not known to
        # be inside the root. The answer is then no, and the error says why. A terminating error
        # would end only an if statement that holds the call, and that caller would go on.
        $isInside = $false
        $PSCmdlet.WriteError($_)
    }

    $isInside
}
```

`Root` must already be an absolute path, and it can be the root of a drive, written `R:\`. When
`Root` is not a full path, such as `.`, `R:`, or `\`, the function looks at another folder. It can
then answer `$true` for a link. The function returns `$false` for `..\secret.txt`, for an absolute
path outside the root, and for a sibling folder whose name starts with the root's name.

The comparison of the two texts is not enough. On Windows, a junction inside the root can point to a
folder outside it. The comparison alone answers that `<junction>\a.txt` is inside the root, but a
file written to that path is created in the other folder. With the loop, the function returns
`$false` for each path through a junction, also when the target of the junction no longer exists. It
returns `$true` for a path where nothing exists yet. It does not look at the parts of the root
itself, so a root that is reached through a junction is still a root.

The function answers `$false` when it cannot look, and reports why with a non-terminating error. It
does so for a junction whose attributes the caller has no right to read, and for a path that
contains a null character. Without the outer `try`, the failed read ends only its own statement. The
function then answers `$true`, unless the caller made the call inside `try` or the function sees the
error preference `Stop`.

The answer is `$false` and not a terminating error, because the function is a guard. A terminating
error in the condition of an `if` ends only that `if` statement. The caller then continues with the
next one, unless its own error preference is `Stop` (ERR-24).

A caller without `try` can have the call in `if (-not (Test-PathInRoot ...)) { return }` and then
read the file. When the function ended with a terminating error, that caller read a file behind a
junction that the function could not look at. `-ErrorAction Stop` on the call did not prevent it.
Only the preference `Stop` in the script did. When the function answered `$false` and wrote the
error, that caller refused, or the script ended and read nothing.

The function still reports the failure, as ERR-13 says for an item that fails. The answer that the
caller receives is the one that changes nothing (STY-52).

The walk starts at the root as it was resolved, with its separator. On Windows PowerShell 5.1,
`[System.IO.Path]::Combine('R:', 'out')` is `R:out`, a path relative to the current directory of
that drive. A walk that starts at `R:` thus looks at the wrong folder.

The function does not see a hard link, because a hard link has no reparse attribute. On Windows, the
function returns `$true` for a file inside the root that is a hard link to a file outside it. A
write to that path changes the content of the other file.

The answer is true for the moment of the check. The function does not see a link that is made
between the check and the use. A folder of cloud files can have the same attribute on every item,
and the function then refuses the paths below it.

**SEC-13.** A parameterized query keeps the value out of the query text:

```powershell
$command = $connection.CreateCommand()
$command.CommandText = 'SELECT Id, Name FROM dbo.Customer WHERE Region = @region'
$null = $command.Parameters.AddWithValue('@region', $Region)
```

**SEC-20.** The classification levels:

| Classification | What it means |
| --- | --- |
| Public | No restrictions, publicly accessible code |
| Internal | Internal use only, basic access controls required |
| Confidential | Sensitive data, enhanced protection required |
| Restricted | Highly sensitive, strict access controls mandatory |
| Top Secret | Maximum security, compartmentalized access |

**SEC-21.** The STRIDE threats and the controls that answer them:

| Threat | Controls |
| --- | --- |
| Spoofing | Identity verification and authentication controls |
| Tampering | Data integrity and code signing requirements |
| Repudiation | Audit logging and non-repudiation controls |
| Information disclosure | Data protection and access controls |
| Denial of service | Availability and resilience measures |
| Elevation of privilege | Authorization and privilege management |

### Code signing (SEC-30 to SEC-35)

`Get-CodeSigningConfiguration` and `Invoke-SecurityScan` stand for the project's own commands. The
configuration of an environment has `CertificateThumbprint` and `TimestampServer`.

```powershell
function Invoke-CodeSigning {
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType('Example.SignedFile')]
    param(
        [Parameter(Mandatory, ValueFromPipeline)]
        [string[]]$FilePath,

        [Parameter()]
        [string]$Environment = 'Development'
    )

    begin {
        # A set with a stated comparison (STY-24): -notin takes '.ps1' with a soft hyphen in it
        # for '.ps1'.
        $allowedExtensions = [System.Collections.Generic.HashSet[string]]::new(
            [string[]]('.ps1', '.psm1', '.psd1', '.ps1xml'), [System.StringComparer]::OrdinalIgnoreCase)
        try {
            # SEC-35: fails when the environment has no signing configuration
            $signingConfig = Get-CodeSigningConfiguration -Environment $Environment -ErrorAction Stop
            # SEC-31: fails when the certificate is not in the store
            $certificatePath = "Cert:\CurrentUser\My\$($signingConfig.CertificateThumbprint)"
            $certificate = Get-Item -LiteralPath $certificatePath -ErrorAction Stop
        } catch {
            $PSCmdlet.ThrowTerminatingError($_)
        }
    }

    process {
        foreach ($file in $FilePath) {
            $problem = $null
            $signature = $null
            try {
                $fileInfo = Get-Item -LiteralPath $file -ErrorAction Stop
                if (-not $allowedExtensions.Contains($fileInfo.Extension)) {
                    # SEC-30
                    $problem = "File type not approved for signing: $($fileInfo.Extension)"
                } else {
                    # SEC-34
                    $scanResult = Invoke-SecurityScan -FilePath $file -ErrorAction Stop
                    if ($scanResult.OverallRisk -in 'Critical', 'High') {
                        $problem = 'Security scan failed: high risk issues found.'
                    } elseif ($PSCmdlet.ShouldProcess($file, 'Sign')) {
                        # SEC-32
                        $signParameters = @{
                            LiteralPath = $file
                            Certificate = $certificate
                            TimestampServer = $signingConfig.TimestampServer
                            ErrorAction = 'Stop'
                        }
                        $signature = Set-AuthenticodeSignature @signParameters
                        if ($signature.Status -ne 'Valid') {
                            # SEC-33
                            $problem = "Signature status is $($signature.Status), not Valid."
                        }
                    }
                }
            } catch {
                $PSCmdlet.WriteError($_)
                continue
            }

            if ($null -ne $problem) {
                $exception = [System.InvalidOperationException]::new("$problem File: '$file'.")
                $category = [System.Management.Automation.ErrorCategory]::InvalidOperation
                $errorRecord = [System.Management.Automation.ErrorRecord]::new(
                    $exception, 'FileNotSigned', $category, $file)
                $PSCmdlet.WriteError($errorRecord)
                continue
            }

            if ($null -ne $signature) {
                [PSCustomObject]@{
                    PSTypeName = 'Example.SignedFile'
                    FilePath = $file
                    SignatureStatus = $signature.Status
                    SignerCertificate = $signature.SignerCertificate.Thumbprint
                    SignedAt = Get-Date
                }
            }
        }
    }
}
```

Each signed file gives one object and each file that is not signed gives one error, so the caller
can count both.

### Security scan (SEC-40 to SEC-42)

```powershell
$scanPatterns = @(
    @{ Risk = 'Critical'; Pattern = '(?i)(password|pwd|pass)\s*[:=]\s*["'']?[^"''\s]{8,}' }
    @{ Risk = 'Critical'; Pattern = '(?i)(api[_-]?key|apikey)\s*[:=]\s*["'']?[a-zA-Z0-9]{20,}' }
    @{ Risk = 'High'; Pattern = '(?i)(secret|token)\s*[:=]\s*["'']?[a-zA-Z0-9]{16,}' }
    @{ Risk = 'High'; Pattern = 'ConvertTo-SecureString\s+-String\s+["''][^"'']+["'']' }
    @{ Risk = 'High'; Pattern = 'Invoke-Expression' }
    @{ Risk = 'High'; Pattern = 'iex\s' }
    @{ Risk = 'Medium'; Pattern = 'Add-Type.*-TypeDefinition' }
)
```

The first pattern flags a password of 8 or more characters, and the second flags an API key of 20 or
more. The third flags a secret or token of 16 or more. In a single-quoted string, a quote character
is written twice. `\'` ends the string. The password pattern also matches
`$password = Get-Secret -Name Db`, so read a match before you report it.

### Secret vault and credential stores (SEC-50 to SEC-55)

The `Get-Secret` call for SEC-50 is the sample under SEC-02 above.

**SEC-51.** Run the check before `Get-Secret`. When the limit is exceeded, end the function with an
error such as `Credential access rate limit exceeded for: <name>`. These rules set no limit. The
project chooses it.

**SEC-52, SEC-53.** `Test-CredentialSecurity` stands for the project's own strength check:

```powershell
$validation = Test-CredentialSecurity -Credential $Credential -SecurityLevel $SecurityLevel
if (-not $validation.IsValid) {
    $message = "Credential does not meet security requirements: $($validation.Errors -join '; ')"
    $exception = [System.ArgumentException]::new($message)
    $category = [System.Management.Automation.ErrorCategory]::InvalidArgument
    $errorRecord = [System.Management.Automation.ErrorRecord]::new(
        $exception, 'CredentialTooWeak', $category, $Name)
    $PSCmdlet.ThrowTerminatingError($errorRecord)
}

$metadata = @{
    StoredBy = [System.Security.Principal.WindowsIdentity]::GetCurrent().Name
    StoredAt = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    SecurityLevel = $SecurityLevel
}
if ($PSCmdlet.ShouldProcess($Name, 'Store credential')) {
    try {
        Set-Secret -Name $Name -Secret $Credential -Vault $VaultName -Metadata $metadata -ErrorAction Stop
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
}
```

The help of `Set-Secret` says that a metadata value must be a string, an integer, or a `DateTime`.
It also says that the call fails when the vault does not support metadata.

**SEC-54, SEC-55.** SEC-06 is about a secret that leaks into output. Some commands write a file on
purpose, because the command exists to hold the secret. Such a file is a credential store, and these
two rules say what it needs. A review reports the file under them and not under SEC-06. A review
still reports a file that is not protected, or a command whose help does not say what the file
holds.

A vault entry needs nothing more from SEC-54 than SEC-53 asks. A file needs both halves, the
permissions and the encryption. SEC-52 applies to a credential in a file as it does to one in a
vault.

"Only the current user has access" means this:

- On Windows, the file does not inherit permissions, and its access list has one entry, for the
  current user. A new file under the user profile inherits three, for `SYSTEM`, for
  `Administrators`, and for the user. With them, it does not meet the rule. An administrator can
  still take ownership of any file. No permission prevents that.
- On Linux and macOS, the file mode is read and write for the owner only, `600`.

A secret that is written before the permissions are set is on disk under the permissions of the
folder. The function below sets them first. It and its tests are files in the standards repository,
under `standards/examples`:

<!-- include: standards/examples/New-PrivateFile.ps1 -->

On Windows, Linux, and macOS, a file made with `Set-Content` alone is open to more than the current
user. The function leaves the one entry or the mode `600`. `Export-Clixml`, `Set-Content`, and
`[System.IO.File]::WriteAllText()` into the file afterwards keep that entry or mode.

`Export-Clixml` of a `PSCredential` holds the password encrypted on Windows only. It uses the Data
Protection API there, so only the same user on the same computer can read the file back. A file made
on one computer does not open on another. On Linux and macOS, the file holds the password as the
hexadecimal digits of its UTF-16 characters, which is encoded and not encrypted. Such a file does
not meet SEC-54 there, whatever its permissions. Use a secret vault.

SEC-55 is for a tool that builds a test environment and must give a person the passwords of the
accounts that it made. It is the caller's choice in every run, so the parameter has no default that
writes the file.
