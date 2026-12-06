function New-PrivateFile {
    <#
    .SYNOPSIS
    Creates a file that only the current user can read, before a secret is written to it.

    .DESCRIPTION
    Creates an empty file, or takes the file that is already there without changing its content,
    and sets its permissions so that only the current user has access. On Windows the file stops
    inheriting permissions and keeps one entry, for the current user. On Linux and macOS the file
    mode becomes read and write for the owner only. The secret is written afterwards, so it is
    never on disk under the permissions of the folder. A file that cannot be created or restricted
    is a terminating error, and a file that this call created is then removed.

    .PARAMETER LiteralPath
    Path of the file. Wildcard characters are not expanded. The folder must exist.

    .EXAMPLE
    $storePath = New-PrivateFile -LiteralPath './service.credential.xml'
    $credential | Export-Clixml -LiteralPath $storePath

    Creates the file with access for the current user only, then writes the credential into it.

    .INPUTS
    None.

    .OUTPUTS
    System.String. The full path of the file.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)]
        [string]$LiteralPath
    )

    $fullPath = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($LiteralPath)
    if (-not $PSCmdlet.ShouldProcess($fullPath, 'Create a file that only the current user can read')) {
        return
    }

    $onWindows = $PSVersionTable.PSVersion.Major -lt 6 -or $IsWindows
    $existed = [System.IO.File]::Exists($fullPath)
    try {
        # OpenOrCreate does not truncate, so a file that is already there keeps its content.
        $stream = [System.IO.File]::Open(
            $fullPath,
            [System.IO.FileMode]::OpenOrCreate,
            [System.IO.FileAccess]::Write,
            [System.IO.FileShare]::None)
        $stream.Dispose()

        if ($onWindows) {
            $currentUser = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
            $security = [System.Security.AccessControl.FileSecurity]::new()
            # The first argument stops inheritance, and the second drops the inherited entries.
            $security.SetAccessRuleProtection($true, $false)
            $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
                $currentUser,
                [System.Security.AccessControl.FileSystemRights]::FullControl,
                [System.Security.AccessControl.AccessControlType]::Allow)
            $security.AddAccessRule($rule)
            Set-Acl -LiteralPath $fullPath -AclObject $security -ErrorAction Stop
        } else {
            $ownerOnly = [System.IO.UnixFileMode]'UserRead, UserWrite'
            [System.IO.File]::SetUnixFileMode($fullPath, $ownerOnly)
        }
    } catch {
        if (-not $existed -and [System.IO.File]::Exists($fullPath)) {
            [System.IO.File]::Delete($fullPath)
        }
        $PSCmdlet.ThrowTerminatingError($_)
    }

    $fullPath
}
