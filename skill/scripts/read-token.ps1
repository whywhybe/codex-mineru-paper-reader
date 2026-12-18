# stdout is a private pipe to reader.py; never run this helper as a display command.
$ErrorActionPreference = 'Stop'
$context = @{credential_step='context'; powershell_version=$PSVersionTable.PSVersion.ToString()}
try {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $context.user_sid = $identity.User.Value
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    $context.is_administrator = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $credentialPath = Join-Path $env:LOCALAPPDATA 'CodexMinerU/token.dpapi'
    try {
        $owner = (Get-Acl -LiteralPath $credentialPath).GetOwner([Security.Principal.SecurityIdentifier]).Value
        $context.credential_owner_matches_user = ($owner -eq $context.user_sid)
    } catch {} # ACL metadata is optional; ownership is not proof of the encrypting identity.
    $context.credential_step = 'read'
    $encrypted = (Get-Content -LiteralPath $credentialPath -Raw).Trim()
    $context.credential_step = 'decrypt'
    $secure = ConvertTo-SecureString $encrypted
    $context.credential_step = 'marshal'
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try {
        $plain = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
        $context.credential_step = 'available'
        [Console]::Error.WriteLine(('MINERU_CREDENTIAL_CONTEXT:' + ($context | ConvertTo-Json -Compress)))
        [Console]::Out.Write($plain)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
        $plain = $null
        $secure.Dispose()
    }
} catch {
    $exception = $_.Exception
    while ($exception.InnerException -and $exception.GetType().Name -notin @('CryptographicException', 'FormatException', 'CommandNotFoundException', 'UnauthorizedAccessException', 'FileNotFoundException')) {
        $exception = $exception.InnerException
    }
    $context.dpapi_error_type = $exception.GetType().Name
    $context.dpapi_hresult = $exception.HResult
    [Console]::Error.WriteLine(('MINERU_CREDENTIAL_CONTEXT:' + ($context | ConvertTo-Json -Compress)))
    exit 1
}
