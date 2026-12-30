# Security Test Template

Use this template to test security controls and the sanitization of input. It has test files for
functions that handle untrusted input, paths, credentials, access rights, or protected data. TST-43
requires security tests for credential handling and input validation.

The [security rules](../powershell-security.instructions.md) have the rules that these tests check.
The [Pester rules](../powershell-pester.instructions.md) have the rules for tests. The files below
pass on Pester 6.3.0 under PowerShell 7.6 and Windows PowerShell 5.1. Each of their tests fails
against a copy of the code that has the defect that the test is for.

Do not use emoji in generated code, documentation, or test output. Use plain text and standard
ASCII characters only (STY-06, TST-07).

## The Code Under Test

The template tests the module `ModuleName` from the [unit test template](./unit-test-template.md).

- `Get-Thing -Name <string[]>` puts each name into the address of a web request. It restricts names
  with an anchored `ValidatePattern` (SEC-11).
- `Read-ThingFile -Root <string> -ChildPath <string>` reads a file below a root folder. It resolves
  the path. When the path is outside the root, it refuses the path with the error ID
  `PathOutsideRoot` (SEC-12).
- `Connect-ThingService -Credential <PSCredential>` signs in to the service. Without a credential,
  it fails with the error ID `CredentialRequired`, and it does not prompt (SEC-05). It writes a
  verbose message. A failed sign-in has the error ID `SignInFailed`.

## The Test File

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    $injectionCases = @(
        @{ Description = 'a command separator'; Text = 'alpha; Remove-Item -Path *' }
        @{ Description = 'a subexpression'; Text = '$(Get-Process)' }
        @{ Description = 'a pipe'; Text = 'alpha | Out-File -FilePath x' }
        @{ Description = 'a relative path'; Text = '../../etc/passwd' }
        @{ Description = 'a quote'; Text = "alpha' OR '1'='1" }
    )

    $traversalCases = @(
        @{ ChildPath = '../outside.txt' }
        @{ ChildPath = 'reports/../../outside.txt' }
        @{ ChildPath = '../root-other/outside.txt' }
        @{ ChildPath = '../../../../etc/shadow' }
    )

    # A backslash is a separator on Windows only, so these patterns are attacks there only.
    $onWindows = $PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows
    $windowsTraversalPatterns = @(
        '..\outside.txt'
        '..\..\Windows\System32\config'
        '..\..\..\secrets\passwords.txt'
        'C:\Windows\System32\SAM'
    )
    $windowsTraversalCases = $windowsTraversalPatterns.ForEach({ @{ ChildPath = $_ } })
}

BeforeAll {
    $moduleRoot = Split-Path -Path $PSScriptRoot -Parent
    $loadedCopies = @(Get-Module -Name ModuleName)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $moduleRoot) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $moduleRoot -ChildPath 'ModuleName.psd1')
    }
}

Describe 'Get-Thing input validation' -Tag 'Security', 'InputValidation' {
    BeforeEach {
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith { }
    }

    It 'Should reject a name that contains <Description>' -ForEach $injectionCases {
        { Get-Thing -Name $Text } |
            Should-Throw -FullyQualifiedErrorId 'ParameterArgumentValidationError,Get-Thing'

        Should-NotInvoke -CommandName Invoke-RestMethod -ModuleName ModuleName
    }
}

Describe 'Read-ThingFile path handling' -Tag 'Security', 'InputValidation' {
    BeforeAll {
        $root = Join-Path -Path $TestDrive -ChildPath 'root'
        $sibling = Join-Path -Path $TestDrive -ChildPath 'root-other'
        $null = New-Item -Path $root -ItemType Directory
        $null = New-Item -Path $sibling -ItemType Directory

        # The files outside the root exist, so a function that followed the path would return them.
        $insidePath = Join-Path -Path $root -ChildPath 'inside.txt'
        $outsidePath = Join-Path -Path $TestDrive -ChildPath 'outside.txt'
        $siblingPath = Join-Path -Path $sibling -ChildPath 'outside.txt'
        Set-Content -LiteralPath $insidePath -Value 'inside' -Encoding ascii
        Set-Content -LiteralPath $outsidePath -Value 'outside' -Encoding ascii
        Set-Content -LiteralPath $siblingPath -Value 'outside' -Encoding ascii
    }

    It 'Should read a file inside the root' {
        Read-ThingFile -Root $root -ChildPath 'inside.txt' | Should-BeString 'inside' -TrimWhitespace
    }

    It 'Should refuse <ChildPath>, which resolves outside the root' -ForEach $traversalCases {
        { Read-ThingFile -Root $root -ChildPath $ChildPath } |
            Should-Throw -FullyQualifiedErrorId 'PathOutsideRoot,Read-ThingFile'
    }

    It 'Should refuse the Windows path <ChildPath>' -ForEach $windowsTraversalCases -Skip:(-not $onWindows) {
        { Read-ThingFile -Root $root -ChildPath $ChildPath } |
            Should-Throw -FullyQualifiedErrorId 'PathOutsideRoot,Read-ThingFile'
    }

    It 'Should refuse an absolute path outside the root' {
        { Read-ThingFile -Root $root -ChildPath $outsidePath } |
            Should-Throw -FullyQualifiedErrorId 'PathOutsideRoot,Read-ThingFile'
    }

    It 'Should refuse a path through a link that leads out of the root' {
        # A junction on Windows and a symbolic link elsewhere, because neither needs elevation.
        # The text of the path is inside the root, and the file behind the link exists.
        $isWindowsHost = $PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows
        $linkPath = Join-Path -Path $root -ChildPath 'link'
        $linkType = if ($isWindowsHost) { 'Junction' } else { 'SymbolicLink' }
        $null = New-Item -Path $linkPath -ItemType $linkType -Value $sibling
        try {
            $childPath = Join-Path -Path 'link' -ChildPath 'outside.txt'

            { Read-ThingFile -Root $root -ChildPath $childPath } |
                Should-Throw -FullyQualifiedErrorId 'PathOutsideRoot,Read-ThingFile'
        } finally {
            # The link is removed as a link. A recursive removal can empty the folder behind it.
            if ($isWindowsHost) {
                [System.IO.Directory]::Delete($linkPath)
            } else {
                [System.IO.File]::Delete($linkPath)
            }
        }
    }
}

Describe 'Connect-ThingService credential handling' -Tag 'Security', 'CredentialHandling' {
    BeforeAll {
        # The password is generated for each run, so the test file stores no secret.
        $secretText = [guid]::NewGuid().ToString('N')
        $password = ConvertTo-SecureString -String $secretText -AsPlainText -Force
        $credential = [System.Management.Automation.PSCredential]::new('svc-test', $password)
        $secretPattern = [regex]::Escape($secretText)
    }

    It 'Should declare Credential as a PSCredential' {
        Get-Command -Name Connect-ThingService |
            Should-HaveParameter -ParameterName Credential -Type ([System.Management.Automation.PSCredential])
    }

    It 'Should fail without prompting when no credential is passed' {
        Mock -CommandName Get-Credential -ModuleName ModuleName -MockWith { }
        Mock -CommandName Read-Host -ModuleName ModuleName -MockWith { }
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith { }

        { Connect-ThingService } |
            Should-Throw -FullyQualifiedErrorId 'CredentialRequired,Connect-ThingService'

        Should-NotInvoke -CommandName Get-Credential -ModuleName ModuleName
        Should-NotInvoke -CommandName Read-Host -ModuleName ModuleName
        Should-NotInvoke -CommandName Invoke-RestMethod -ModuleName ModuleName
    }

    It 'Should validate credential authentication' {
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith {
            throw [System.UnauthorizedAccessException]::new('The service refused the credential.')
        }
        $validSignIn = @{
            CommandName = 'Invoke-RestMethod'
            ModuleName = 'ModuleName'
            ParameterFilter = { $Credential.UserName -eq 'svc-test' }
        }
        Mock @validSignIn -MockWith { [PSCustomObject]@{ sessionId = 'session-1' } }
        $invalidCredential = [System.Management.Automation.PSCredential]::new('svc-unknown', $password)
        $refused = @{
            FullyQualifiedErrorId = 'SignInFailed,Connect-ThingService'
            ExceptionMessage = '*Sign-in*failed*'
        }

        # The valid credential must work. With -ErrorAction Stop, any error fails the test.
        $session = Connect-ThingService -Credential $credential -ErrorAction Stop
        $session.SessionId | Should-Be 'session-1'

        # The invalid credential must fail.
        { Connect-ThingService -Credential $invalidCredential } | Should-Throw @refused
    }

    It 'Should not expose credentials in logs or output' {
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith {
            [PSCustomObject]@{ sessionId = 'session-1' }
        }

        $output = Connect-ThingService -Credential $credential -Verbose -InformationAction Continue *>&1
        $text = $output | Out-String

        # The first assertion proves that the verbose stream was captured.
        $text | Should-MatchString 'Signing in'
        $text | Should-NotMatchString ([regex]::Escape($credential.UserName))
        $text | Should-NotMatchString $secretPattern
    }

    It 'Should not expose the password in the error when sign-in fails' {
        Mock -CommandName Invoke-RestMethod -ModuleName ModuleName -MockWith {
            throw [System.UnauthorizedAccessException]::new('The service refused the credential.')
        }

        $failure = { Connect-ThingService -Credential $credential } |
            Should-Throw -FullyQualifiedErrorId 'SignInFailed,Connect-ThingService'

        $failure.Exception.Message | Should-NotMatchString $secretPattern
        ($failure | Out-String) | Should-NotMatchString $secretPattern
    }
}
```

## Tests Against Stand-In Functions

The module of this template has none of these: an e-mail parameter, a free-text parameter, a
credential cache, a role check, encryption, or password hashing. The tests for those controls thus
run against a small replacement module that the template defines itself. In a project, the functions
under test are those of the project. This sample omits comment-based help to stay short (DOC-01).

```powershell
# Tests/TestHelpers/SecuritySample.psm1
Set-StrictMode -Version Latest

$script:credentialCache = @{}


function ConvertTo-ThingOwner {
    [CmdletBinding()]
    [OutputType('SecuritySample.Owner')]
    param(
        [Parameter(Mandatory)]
        [ValidateLength(3, 254)]
        [ValidatePattern('^[^@\s.]+(\.[^@\s.]+)*@[^@\s.]+(\.[^@\s.]+)+$')]
        [string]$EmailAddress,

        [Parameter(Mandatory)]
        [ValidateLength(1, 256)]
        [ValidateScript({ -not [string]::IsNullOrWhiteSpace($_) })]
        [string]$DisplayName
    )

    [PSCustomObject]@{
        PSTypeName = 'SecuritySample.Owner'
        EmailAddress = $EmailAddress
        DisplayName = $DisplayName
    }
}


function ConvertTo-ThingNote {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [ValidateLength(1, 1000)]
        [string]$Text
    )

    # A note is free text, which no allow-list can constrain (SEC-11). It is only ever data here:
    # it never becomes part of command text that the function builds (SEC-10).
    $words = @($Text -split '\s+' | Where-Object { $_ })
    $words -join ' '
}


function Add-CachedCredential {
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)]
        [System.Management.Automation.PSCredential]
        [System.Management.Automation.Credential()]
        $Credential
    )

    # The cache keeps the PSCredential object, so the password stays a SecureString.
    if ($PSCmdlet.ShouldProcess($Credential.UserName, 'Cache credential')) {
        $script:credentialCache[$Credential.UserName] = $Credential
    }
}


function Get-CredentialCache {
    [CmdletBinding()]
    [OutputType('SecuritySample.CacheEntry')]
    param()

    foreach ($cachedCredential in $script:credentialCache.Values) {
        [PSCustomObject]@{
            PSTypeName = 'SecuritySample.CacheEntry'
            Credential = $cachedCredential
        }
    }
}


function Get-CurrentUserRole {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    'User'
}


function Get-CurrentSession {
    [CmdletBinding()]
    [OutputType('SecuritySample.Session')]
    param()

    # There is no session until a test supplies one.
}


function Test-PathAccess {
    [CmdletBinding()]
    [OutputType([bool])]
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    Test-Path -LiteralPath $Path
}


function Invoke-PrivilegedAction {
    [CmdletBinding()]
    param(
        [string]$Path = ''
    )

    Write-Verbose "The privileged action ran for '$Path'."
}


function Invoke-AdminTask {
    [CmdletBinding()]
    param(
        [ValidateSet('User', 'Administrator')]
        [string]$RequiredRole = 'Administrator',

        [string]$Path = '',

        [switch]$RequireValidSession
    )

    $denial = $null
    if ($RequireValidSession) {
        $session = Get-CurrentSession
        if ($null -eq $session -or -not $session.Valid) {
            $denial = 'InvalidSession', 'Access denied: invalid session.'
        }
    }

    if ($null -eq $denial -and (Get-CurrentUserRole) -ne $RequiredRole) {
        $denial = 'InsufficientPrivileges', 'Access denied: insufficient privileges.'
    }

    if ($null -eq $denial -and $Path -and -not (Test-PathAccess -Path $Path)) {
        $denial = 'PathAccessDenied', 'Access denied to the path.'
    }

    if ($null -ne $denial) {
        $exception = [System.UnauthorizedAccessException]::new($denial[1])
        $category = [System.Management.Automation.ErrorCategory]::PermissionDenied
        $errorRecord = [System.Management.Automation.ErrorRecord]::new($exception, $denial[0], $category, $Path)
        $PSCmdlet.ThrowTerminatingError($errorRecord)
    }

    Invoke-PrivilegedAction -Path $Path
}


function Protect-ThingData {
    [CmdletBinding()]
    [OutputType('SecuritySample.ProtectedData')]
    param(
        [Parameter(Mandatory)]
        [string]$Data,

        [Parameter(Mandatory)]
        [ValidateCount(32, 32)]
        [byte[]]$Key
    )

    $aes = [System.Security.Cryptography.Aes]::Create()
    try {
        $aes.Key = $Key
        $aes.GenerateIV()
        $plainBytes = [System.Text.Encoding]::UTF8.GetBytes($Data)
        $cipherBytes = $aes.CreateEncryptor().TransformFinalBlock($plainBytes, 0, $plainBytes.Length)
        $initializationVector = $aes.IV
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    } finally {
        $aes.Dispose()
    }

    [PSCustomObject]@{
        PSTypeName = 'SecuritySample.ProtectedData'
        EncryptedData = [System.Convert]::ToBase64String($cipherBytes)
        EncryptionAlgorithm = 'AES-256-CBC'
        IV = [System.Convert]::ToBase64String($initializationVector)
    }
}


function Invoke-SecureTransmission {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Payload,

        [Parameter(Mandatory)]
        [uri]$Endpoint
    )

    try {
        $null = Invoke-RestMethod -Uri $Endpoint -Method Post -Body $Payload -ErrorAction Stop
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    }
}


function Send-ThingData {
    [CmdletBinding()]
    [OutputType('SecuritySample.TransmissionResult')]
    param(
        [Parameter(Mandatory)]
        [string]$Data,

        [Parameter(Mandatory)]
        [ValidateCount(32, 32)]
        [byte[]]$Key,

        [Parameter(Mandatory)]
        [uri]$Endpoint
    )

    $protectedData = Protect-ThingData -Data $Data -Key $Key
    Invoke-SecureTransmission -Payload $protectedData.EncryptedData -Endpoint $Endpoint

    [PSCustomObject]@{
        PSTypeName = 'SecuritySample.TransmissionResult'
        Success = $true
        Encrypted = $true
    }
}


function ConvertTo-PasswordHash {
    [CmdletBinding()]
    [OutputType('SecuritySample.PasswordHash')]
    param(
        [Parameter(Mandatory)]
        [System.Security.SecureString]$Password
    )

    $salt = [byte[]]::new(16)
    $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $generator.GetBytes($salt)
        $plainText = [System.Net.NetworkCredential]::new('', $Password).Password
        $deriveBytes = [System.Security.Cryptography.Rfc2898DeriveBytes]::new(
            $plainText, $salt, 100000, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
        $hash = $deriveBytes.GetBytes(32)
        $deriveBytes.Dispose()
    } catch {
        $PSCmdlet.ThrowTerminatingError($_)
    } finally {
        $generator.Dispose()
    }

    [PSCustomObject]@{
        PSTypeName = 'SecuritySample.PasswordHash'
        HashedPassword = [System.Convert]::ToBase64String($hash)
        Salt = [System.Convert]::ToBase64String($salt)
        Algorithm = 'PBKDF2'
    }
}
```

The test file for these functions:

```powershell
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '6.3.0' }

BeforeDiscovery {
    $invalidEmailPatterns = @(
        'notanemail'
        '@domain.com'
        'user@'
        'user..name@domain.com'
        'user@domain'
    )
    $invalidEmailCases = $invalidEmailPatterns.ForEach({ @{ InvalidEmail = $_ } })
}

BeforeAll {
    $helperPath = Join-Path -Path $PSScriptRoot -ChildPath 'TestHelpers'
    $loadedCopies = @(Get-Module -Name SecuritySample)
    if ($loadedCopies.Count -ne 1 -or $loadedCopies[0].ModuleBase -ne $helperPath) {
        # The copy in this folder is the code under test, and it has to be the only one loaded.
        $loadedCopies | Remove-Module -Force
        Import-Module -Name (Join-Path -Path $helperPath -ChildPath 'SecuritySample.psm1')
    }

    # The password is generated for each run, so the test file stores no secret.
    $secretText = [guid]::NewGuid().ToString('N')
    $password = ConvertTo-SecureString -String $secretText -AsPlainText -Force
    $credential = [System.Management.Automation.PSCredential]::new('cache-test', $password)
    $secretPattern = [regex]::Escape($secretText)
}

Describe 'ConvertTo-ThingOwner input validation' -Tag 'Security', 'InputValidation' {
    BeforeAll {
        $rejectedAddress = @{
            FullyQualifiedErrorId = 'ParameterArgumentValidationError,ConvertTo-ThingOwner'
            ExceptionMessage = '*EmailAddress*'
        }
        $rejectedName = @{
            FullyQualifiedErrorId = 'ParameterArgumentValidationError*,ConvertTo-ThingOwner'
            ExceptionMessage = '*DisplayName*'
        }
    }

    It 'Should accept a valid address and name' {
        $owner = ConvertTo-ThingOwner -EmailAddress 'ann@example.com' -DisplayName 'Ann'

        $owner.EmailAddress | Should-Be 'ann@example.com'
    }

    It 'Should reject invalid email format: <InvalidEmail>' -ForEach $invalidEmailCases {
        { ConvertTo-ThingOwner -EmailAddress $InvalidEmail -DisplayName 'Ann' } |
            Should-Throw @rejectedAddress
    }

    It 'Should validate parameter length limits' {
        $oversizedInput = 'x' * 10000

        { ConvertTo-ThingOwner -EmailAddress 'ann@example.com' -DisplayName $oversizedInput } |
            Should-Throw @rejectedName
    }

    It 'Should reject <Description> input' -ForEach @(
        @{ Description = 'null'; Value = $null }
        @{ Description = 'empty'; Value = '' }
        @{ Description = 'whitespace-only'; Value = '   ' }
    ) {
        { ConvertTo-ThingOwner -EmailAddress 'ann@example.com' -DisplayName $Value } |
            Should-Throw @rejectedName
    }
}

Describe 'ConvertTo-ThingNote free text' -Tag 'Security', 'InputValidation' {
    It 'Should not run a command that the text carries' {
        # The function accepts this text, so no error shows what became of it. The payload would
        # create the file, and the file is the evidence that does not depend on what the
        # function returns.
        $markerPath = Join-Path -Path $TestDrive -ChildPath 'injection-marker.txt'
        $payload = "alpha; Set-Content -LiteralPath '$markerPath' -Value ran"

        $note = ConvertTo-ThingNote -Text $payload

        Test-Path -LiteralPath $markerPath | Should-BeFalse
        $note | Should-Be $payload
    }
}

Describe 'Credential caching' -Tag 'Security', 'CredentialHandling' {
    It 'Should implement secure credential caching' {
        Add-CachedCredential -Credential $credential

        $cacheContent = @(Get-CredentialCache)
        if ($cacheContent.Count -eq 0) {
            Set-ItResult -Inconclusive -Because 'no credential cache was produced to inspect'
        }

        $cacheText = $cacheContent | Format-List -Property * | Out-String
        $cacheText | Should-MatchString 'Credential'
        $cacheText | Should-NotMatchString $secretPattern
        $cacheText | Should-NotMatchString ([regex]::Escape($credential.UserName))
    }
}

Describe 'Invoke-AdminTask access control' -Tag 'Security', 'AccessControl' {
    BeforeEach {
        Mock -CommandName Get-CurrentUserRole -ModuleName SecuritySample -MockWith { 'Administrator' }
        Mock -CommandName Invoke-PrivilegedAction -ModuleName SecuritySample -MockWith { }
    }

    It 'Should deny access when the role is insufficient' {
        Mock -CommandName Get-CurrentUserRole -ModuleName SecuritySample -MockWith { 'User' }
        $denied = @{
            FullyQualifiedErrorId = 'InsufficientPrivileges,Invoke-AdminTask'
            ExceptionMessage = '*insufficient privileges*'
        }

        { Invoke-AdminTask -RequiredRole 'Administrator' } | Should-Throw @denied

        # The assertion that matters: the action never ran.
        Should-NotInvoke -CommandName Invoke-PrivilegedAction -ModuleName SecuritySample
    }

    It 'Should allow access when the role is sufficient' {
        Invoke-AdminTask -RequiredRole 'Administrator' -ErrorAction Stop

        Should-Invoke -CommandName Invoke-PrivilegedAction -ModuleName SecuritySample -Times 1 -Exactly
    }

    It 'Should validate file system permissions' {
        Mock -CommandName Test-PathAccess -ModuleName SecuritySample -MockWith { $false }
        $restrictedPath = Join-Path -Path $TestDrive -ChildPath 'restricted'
        $denied = @{
            FullyQualifiedErrorId = 'PathAccessDenied,Invoke-AdminTask'
            ExceptionMessage = '*access denied*'
        }

        { Invoke-AdminTask -Path $restrictedPath } | Should-Throw @denied

        Should-NotInvoke -CommandName Invoke-PrivilegedAction -ModuleName SecuritySample
    }

    It 'Should reject an invalid session' {
        Mock -CommandName Get-CurrentSession -ModuleName SecuritySample -MockWith { }
        $denied = @{
            FullyQualifiedErrorId = 'InvalidSession,Invoke-AdminTask'
            ExceptionMessage = '*invalid session*'
        }

        { Invoke-AdminTask -RequireValidSession } | Should-Throw @denied

        Should-NotInvoke -CommandName Invoke-PrivilegedAction -ModuleName SecuritySample
    }

    It 'Should accept a valid session' {
        Mock -CommandName Get-CurrentSession -ModuleName SecuritySample -MockWith {
            [PSCustomObject]@{ Valid = $true; UserId = 'test-user' }
        }

        Invoke-AdminTask -RequireValidSession -ErrorAction Stop

        Should-Invoke -CommandName Invoke-PrivilegedAction -ModuleName SecuritySample -Times 1 -Exactly
    }
}

Describe 'Data protection' -Tag 'Security', 'DataProtection' {
    BeforeAll {
        # The key is generated for each run as well.
        $key = [byte[]]::new(32)
        $generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
        $generator.GetBytes($key)
        $generator.Dispose()
    }

    It 'Should encrypt sensitive data at rest' {
        $sensitiveData = 'Confidential Information 12345'

        $result = Protect-ThingData -Data $sensitiveData -Key $key

        # The data is encrypted: it is not plain text, and not plain text in another encoding.
        $result.EncryptedData | Should-NotBeEmptyString
        $result.EncryptedData | Should-NotMatchString 'Confidential Information'
        $storedBytes = [System.Convert]::FromBase64String($result.EncryptedData)
        [System.Text.Encoding]::UTF8.GetString($storedBytes) | Should-NotMatchString 'Confidential Information'

        # The encryption metadata is present.
        $result.EncryptionAlgorithm | Should-Be 'AES-256-CBC'
        $result.IV | Should-NotBeEmptyString
    }

    It 'Should implement secure data transmission' {
        Mock -CommandName Invoke-SecureTransmission -ModuleName SecuritySample -MockWith { }
        $serviceEndpoint = 'https://api.example.test/'

        $result = Send-ThingData -Data 'Sensitive transmission data' -Key $key -Endpoint $serviceEndpoint

        $result.Success | Should-BeTrue
        $result.Encrypted | Should-BeTrue
        $encryptedTransmission = @{
            CommandName = 'Invoke-SecureTransmission'
            ModuleName = 'SecuritySample'
            ExclusiveFilter = { $Payload -and $Payload -notmatch 'Sensitive transmission data' }
        }
        Should-Invoke @encryptedTransmission -Times 1 -Exactly
    }

    It 'Should securely hash passwords' {
        $result = ConvertTo-PasswordHash -Password $password
        $second = ConvertTo-PasswordHash -Password $password

        # The password is hashed, not stored as plain text.
        $result.HashedPassword | Should-NotBeEmptyString
        $result.HashedPassword | Should-NotMatchString $secretPattern

        # A salt is used, so the same password gives a different hash each time.
        $result.Salt | Should-NotBeEmptyString
        $second.HashedPassword | Should-NotBe $result.HashedPassword

        # The algorithm is an accepted one. There is no Should-BeIn; Should-Any over the list
        # states the same thing.
        'SHA256', 'SHA512', 'bcrypt', 'scrypt', 'PBKDF2' | Should-Any { $_ -eq $result.Algorithm }
    }
}
```

## What The Template Shows

### Attack Data Is Built During Discovery

The lists for `-ForEach` must exist during discovery, so the file builds them in `BeforeDiscovery`
(TST-02). A list built in `BeforeAll` is `$null` at that point. The result then depends on how the
code makes the cases from the list:

| Cases made from a `$null` list with | Result |
| --- | --- |
| `$list \| ForEach-Object { @{ Text = $_ } }` | One test with `$null` as its value. It can pass, and the run looks complete. |
| `foreach ($item in $list) { @{ Text = $item } }` | No cases. Discovery of the file fails. |
| `$list.ForEach({ @{ Text = $_ } })` | No cases. Discovery of the file fails. |

To make cases from a list of patterns, use the `.ForEach()` method. The Windows paths and the e-mail
addresses show it. When a case needs a description beside its value, write the hashtables directly,
as the injection cases do. Do not build cases with `ForEach-Object`.

Do not add `-AllowNullOrEmptyForEach` in a security test file either (TST-30). An empty list of
attacks must stop the run.

This code shows how many tests a file has, and does not run them:

```powershell
$configuration = New-PesterConfiguration
$configuration.Run.Path = './Tests'
$configuration.Run.SkipRun = $true
$configuration.Run.PassThru = $true
$discovered = Invoke-Pester -Configuration $configuration
$discovered.TotalCount
```

### Attack Strings Are Quoted Literally

Write a pattern that contains `$` in single quotes. In double quotes, PowerShell expands it before
the test runs. The function then receives the output of the command and not the attack:

```powershell
# Compliant: the function receives the text
@{ Description = 'a subexpression'; Text = '$(Get-Process)' }

# Non-compliant: the function receives a list of processes
@{ Description = 'a subexpression'; Text = "$(Get-Process)" }
```

### Both Kinds Of Path Separator Are Tested

A pattern written with `/` is an attack on every platform. A pattern written with `\` is an attack
on Windows only, and so is an absolute path of Windows such as `C:\Windows\System32\SAM`. A
backslash is a separator there. On Linux and macOS, it is an ordinary character, and
`..\outside.txt` names a file inside the root.

The template thus keeps two separate lists and skips the Windows list on other platforms. When a
function is tested with only one kind of separator, it can still be open to the other.

### The Unsafe Outcome Must Be Possible

Only a test that fails without the control shows that the control works:

- The files outside the root exist. Without the check, `Read-ThingFile` would return their content,
  and `Should-Throw` would fail.
- The link goes to a folder that contains a file, and the text of the path through the link is
  inside the root. A `Read-ThingFile` that only compares the resolved path with the root raised no
  error, and the test failed. The test makes the link itself. In `finally`, it removes the link, as
  a link, before Pester removes `$TestDrive`.
- With the mock of `Invoke-RestMethod`, `Should-NotInvoke` can show that a rejected name never
  reached the service. An error ID alone would not show that.
- The first assertion on the captured text shows that the verbose stream is in it. An empty capture
  would pass the second assertion and show nothing.
- `ConvertTo-ThingOwner` accepts a valid address and a valid name. The rejections are thus not the
  work of a function that rejects everything.
- `ConvertTo-ThingNote` accepts the injection payload, so no error shows what the function did with
  it. The payload would create a file under `$TestDrive`, and the test asserts that the file is not
  there (TST-43). These results were measured with a copy of the function that builds a command with
  `Invoke-Expression`:
  - That assertion failed.
  - A test that compared only the start of the returned value passed, although the file existed.

  The versions were Pester 6.3.0 with PowerShell 7.6.11, PowerShell 7.7.1, and Windows PowerShell
  5.1. When parameter binding refuses a payload, the payload needs no such marker, because the body
  of the function never runs. The `Get-Thing` cases show that with `Should-NotInvoke`.
- The encryption test also decodes the stored value. Without that assertion, a function that only
  encoded the text as Base64 passed the test.

### No Secret Is Stored In The Test File

SEC-01 and SEC-04 apply to test files. The test generates the password at run time. It converts the
password with `ConvertTo-SecureString -AsPlainText`. That is permitted only because the value is not
a literal and is not stored in source. A random value is also a better marker than a fixed one,
because it cannot be in the output by accident. The test generates the encryption key the same way.

### Every Stream Is Captured

`*>&1` merges the error, warning, verbose, debug, and information streams into the output. The call
passes `-Verbose`, because without it nothing is written to the verbose stream. It also passes
`-InformationAction Continue`, so that the preference of the session cannot suppress the information
stream. The test then asserts that neither the user name nor the password is in the captured text.

Do not add `-Debug` in a test that must run on Windows PowerShell 5.1. There, `Write-Debug` then
asks for confirmation, which fails in a non-interactive session. On PowerShell 7, `-Debug` only
enables the stream.

### A Value Used As A Pattern Is Escaped

`Should-MatchString` and `Should-NotMatchString` take a regular expression. A password or a
connection string can contain characters such as `.`, `$`, `(`, and `\`. Thus pass such a value
through `[regex]::Escape()`. These results were measured on Pester 6.3.0 with
`Should-NotMatchString`:

| Unescaped value | What happens |
| --- | --- |
| `Pa$$w0rd`, in a text that contains it | The assertion passes. `$` anchors the pattern, so the assertion does not find the leak. |
| `db.example`, in a text that contains `dbXexample` | The assertion fails. `.` matches any character, so the assertion reports other text as the secret. |
| `abc(def` | The test fails with an error about an invalid pattern. |

### The Error Is Asserted, Not Only Caught

`Should-Throw` returns the error record, and the test asserts on its message. Do not write the
assertions in the `catch` block of a `try` statement. When the function does not throw, that block
does not run, and the test passes.

The tests assert a rejection by its error ID. Where the message is part of what the caller sees, the
same call adds a message pattern. The pattern needs wildcards:
`-ExceptionMessage '*access denied*'`. For a parameter that a validation attribute rejects, the
pattern names the parameter, because several parameters share the error ID
`ParameterArgumentValidationError`.

### Both Outcomes Of A Sign-In

The sign-in test shows that a valid credential works and that an invalid one fails. There is no
`Should-NotThrow` (TST-16). The test thus makes the valid call directly with `-ErrorAction Stop`,
and any error fails the test.

### What The Function Must Not Do

For a refusal, `Should-NotInvoke` on the protected action is stronger evidence than `Should-Throw`,
because a function can throw after it did the damage. The access-control tests assert both for a
role, a path, and a session. For SEC-05, mock `Get-Credential` and `Read-Host` in the module. Assert
that the function called neither. With the mocks, a defective function also does not wait for input.

### The Shape Of An Object

There is no `Should -HaveProperty` operator in Pester, and no `Should-HaveProperty` assertion.
Assert the shape instead. Start with the count. Then assert the properties of every item.

```powershell
$records | Should-BeCollection -Count 5
$records | Should-All { $null -ne $_.UserId -and $null -ne $_.Action -and $null -ne $_.Timestamp }
```

### A Test That Has Nothing To Inspect

When the function made no cache, the caching test calls `Set-ItResult -Inconclusive`. Pester then
reports the test as inconclusive, not as passed. A missing cache thus cannot look like a safe one.

## Security Test Guidelines

### Input Validation Testing

- Test all forms of malicious input.
- Test the limits on the length of a parameter value.
- Test encoding and special characters.
- Test that the code prevents path traversal, also for a path through a symbolic link or a junction
  (SEC-12).
- Test attempts to inject a command. Assert that the payload did not run (TST-43).

### Credential Security Testing

- Test that the code never writes credentials to a log or to its output (SEC-06).
- Test `SecureString` handling.
- Test the authentication mechanisms.
- Test the security of credential caching.
- Test that the code transmits credentials securely.

### Access Control Testing

- Test role-based access control.
- Check the file system permissions.
- Test session management.
- Test that the code enforces authorization.
- Test that the code prevents an escalation of privileges.

### Data Protection Testing

- Test encryption at rest and in transit.
- Test that the code handles data securely.
- Test password hashing algorithms.
- Test that the code removes data securely.
- Test data anonymization features.

### Error Handling Security

- Make sure that error messages contain no sensitive data (SEC-06).
- Test what information an error discloses.
- Test error handling under attack conditions.
- Test that the code fails in a controlled way.
