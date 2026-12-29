#Requires -Version 7.4

function Connect-IdEntityEntra {
<#
.SYNOPSIS
    Connects to Microsoft Entra ID via the Microsoft Graph PowerShell SDK
    (primary) or the Microsoft.Entra module (alternative).

.DESCRIPTION
    Thin wrapper over Connect-MgGraph (or Connect-Entra with
    -UseEntraModule) with:

      - Interactive delegated sign-in (default, browser) with -Scopes.
      - -UseDeviceCode for device-code flow.
      - -AppOnly with -TenantId + -ClientId + -CertificateThumbprint (cert)
        or -ClientSecret (secure string; passed as the SDK's
        -ClientSecretCredential).
      - -Environment for the national clouds (Global, USGov, USGovDoD,
        Germany, China, Canary).

    The connect cmdlet is resolved across submodule-only installs
    (Microsoft.Graph.* / Microsoft.Entra.*) by module-name prefix; the meta
    module is not required.

    The parameter splat is adapted to the resolved cmdlet's parameter names
    and aliases. Parameters that define the requested authentication flow
    (UseDeviceCode, ClientSecretCredential, CertificateThumbprint, ClientId,
    TenantId, Environment, Scopes, NoWelcome) must bind: if the loaded SDK
    does not accept one, the call fails with IdEntityEntraParameterUnsupported
    instead of signing in with a different flow. Other parameters the SDK
    does not accept are skipped with a verbose message.

    If no backend module is installed, you are offered an interactive
    install (the AD half of IdEntity works without either module).

.PARAMETER Scopes
    Additional delegated Graph scopes requested at sign-in, on top of the
    cmdlet defaults (see docs/entra-scopes.md).
.PARAMETER UseDeviceCode
    Authenticate with the device-code flow (no browser on this machine).
    Passed as UseDeviceCode; requires a backend connect cmdlet that accepts
    UseDeviceCode (or one of its aliases), otherwise
    IdEntityEntraParameterUnsupported is thrown.
.PARAMETER AppOnly
    Authenticate as the app itself (client credentials flow) instead of as a
    signed-in user. Requires -TenantId and -ClientId plus a certificate or
    secret.
.PARAMETER ClientId
    The application (client) ID for app-only authentication.
.PARAMETER TenantId
    The Entra tenant ID (or verified domain name) to authenticate into.
.PARAMETER CertificateThumbprint
    Thumbprint of the certificate used to sign the app-only token. Mutually
    exclusive with -ClientSecret.
.PARAMETER ClientSecret
    The app-only client secret. Mutually exclusive with
    -CertificateThumbprint; certificate auth is preferred.
.PARAMETER Environment
    The national cloud to target: Global (default), USGov, USGovDoD,
    Germany, or China.
.PARAMETER UseEntraModule
    Prefer the Microsoft.Entra authentication module (Connect-Entra) over
    Microsoft.Graph when both are installed. Either backend works from its
    submodules alone.
.PARAMETER NoWelcome
    Suppress the sign-in banner output.
.EXAMPLE
    Connect-IdEntityEntra -Scopes User.ReadWrite.All, Group.ReadWrite.All

.EXAMPLE
    Connect-IdEntityEntra -AppOnly -TenantId $tid -ClientId $cid -CertificateThumbprint $thumb

.EXAMPLE
    Connect-IdEntityEntra -UseEntraModule -Scopes User.Read.All
#>
    [CmdletBinding()]
    param(
        [string[]]$Scopes,
        [switch]$UseDeviceCode,
        [switch]$AppOnly,
        [string]$ClientId,
        [string]$TenantId,
        [string]$CertificateThumbprint,
        [securestring]$ClientSecret,
        [ValidateSet('Global', 'USGov', 'USGovDoD', 'Germany', 'China', 'Canary')]
        [string]$Environment = 'Global',
        [switch]$UseEntraModule,
        [switch]$NoWelcome
    )
    process {
        try {
            $backend = Get-IdEntityEntraBackend -UseEntraModule:$UseEntraModule.IsPresent -Import
        }
        catch {
            if ($_.FullyQualifiedErrorId -ne 'IdEntityEntraBackendMissing') { throw }
            # Offer an interactive install; the AD half works without a backend.
            $moduleToInstall = if ($UseEntraModule) { 'Microsoft.Entra' } else { 'Microsoft.Graph' }
            $answer = Read-Host -Prompt ("'{0}' is not installed. Install it now for the current user? (y/n)" -f $moduleToInstall)
            if ($answer -notmatch '^(?i)y') {
                throw (ConvertTo-IdEntityErrorRecord -Message "Cannot connect: '$moduleToInstall' is not installed. The on-prem AD (LDAP) half of IdEntity keeps working without it." -ErrorId 'IdEntityEntraBackendMissing' -Category NotInstalled)
            }
            Install-Module -Name $moduleToInstall -Scope CurrentUser -Force -AllowClobber
            $backend = Get-IdEntityEntraBackend -UseEntraModule:$UseEntraModule.IsPresent -Import
        }

        $connectCommand = 'Connect-MgGraph'
        $resolution = Resolve-IdEntityEntraCommand -Command $connectCommand -Backend $backend
        if (-not $resolution) {
            $shownName = if ($backend.Type -eq 'Entra') { 'Connect-Entra' } else { 'Connect-MgGraph' }
            throw (ConvertTo-IdEntityErrorRecord -Message ("The backend module '{0}' does not expose '{1}'." -f $backend.ModuleName, $shownName) -ErrorId 'IdEntityEntraCommandNotFound' -Category ObjectNotFound -TargetObject $shownName)
        }
        $resolved = $resolution.Command
        $connectCommand = $resolution.Name

        $splat = @{}
        if ($Scopes) { $splat['Scopes'] = $Scopes }
        if ($UseDeviceCode) { $splat['UseDeviceCode'] = $true }
        if ($ClientId) { $splat['ClientId'] = $ClientId }
        if ($TenantId) { $splat['TenantId'] = $TenantId }
        if ($CertificateThumbprint) { $splat['CertificateThumbprint'] = $CertificateThumbprint }
        if ($ClientSecret) {
            $splat['ClientSecretCredential'] = [pscredential]::new('client', $ClientSecret)
        }
        if ($Environment -and $Environment -ne 'Global') { $splat['Environment'] = $Environment }
        if ($NoWelcome) { $splat['NoWelcome'] = $true }

        # Parameters that define the requested auth flow: they must bind to the
        # connect cmdlet or the request fails loudly (never silently dropped).
        $requiredParameters = @('UseDeviceCode', 'ClientSecretCredential', 'CertificateThumbprint', 'ClientId', 'TenantId', 'Environment', 'Scopes', 'NoWelcome')
        $parameterAlternates = @{
            UseDeviceCode          = @('UseDeviceAuthentication', 'DeviceCode', 'DeviceAuth', 'Device')
            ClientSecretCredential = @('SecretCredential', 'Credential')
            Environment            = @('EnvironmentName', 'NationalCloud')
        }
        # Connect-Entra exposes no parameter metadata in a fresh process even
        # after Import-Module (its .Parameters is empty); when the resolved
        # command has no metadata at all, the documented Graph-compatible
        # parameter names are treated as accepted.
        $hasParameterMetadata = ($null -ne $resolved.Parameters -and $resolved.Parameters.Count -gt 0)

        # Adapt the splat to the loaded SDK's parameter surface (names and
        # aliases alike).
        $adapted = @{}
        foreach ($key in @($splat.Keys)) {
            $requestedKey = [string]$key
            $boundKey = $null
            if (-not $hasParameterMetadata) {
                $boundKey = $requestedKey
            }
            else {
                $candidates = @($requestedKey)
                if ($parameterAlternates.ContainsKey($requestedKey)) {
                    $candidates += @($parameterAlternates[$requestedKey])
                }
                foreach ($candidateName in $candidates) {
                    if ($resolved.Parameters.ContainsKey($candidateName)) {
                        $boundKey = $candidateName
                        break
                    }
                    $aliasParameter = $resolved.Parameters.Values | Where-Object { @($_.Aliases) -contains $candidateName } | Select-Object -First 1
                    if ($aliasParameter) {
                        $boundKey = $candidateName
                        break
                    }
                }
            }
            if ($boundKey) {
                $adapted[$boundKey] = $splat[$key]
            }
            elseif ($requiredParameters -contains $requestedKey) {
                if ($requestedKey -eq 'UseDeviceCode') {
                    throw (ConvertTo-IdEntityErrorRecord -Message ("The backend cmdlet '{0}' does not accept the device-code parameter; the SDK version may be unsupported." -f $connectCommand) -ErrorId 'IdEntityEntraParameterUnsupported' -Category InvalidArgument -TargetObject $requestedKey)
                }
                throw (ConvertTo-IdEntityErrorRecord -Message ("The backend cmdlet '{0}' does not accept parameter '-{1}'; it defines the requested authentication flow and cannot be skipped (SDK version may be unsupported)." -f $connectCommand, $requestedKey) -ErrorId 'IdEntityEntraParameterUnsupported' -Category InvalidArgument -TargetObject $requestedKey)
            }
            else {
                Write-Verbose ("Parameter '-{0}' is not accepted by '{1}'; skipping (SDK version difference)." -f $requestedKey, $connectCommand)
            }
        }

        try {
            & $resolved @adapted
        }
        catch {
            $graphException = [IdEntityGraphException]::new("Connect-IdEntityEntra failed: {0}" -f $_.Exception.Message)
            throw (ConvertTo-IdEntityErrorRecord -Message $graphException.Message -ErrorId 'IdEntityGraphError' -Category ConnectionError -TargetObject $connectCommand)
        }
        $script:IdEntityEntraBackend = @{
            ModuleName     = $backend.ModuleName
            Type           = $backend.Type
            Connected      = $true
            ConnectedAtUtc = [datetimeoffset]::UtcNow
        }
        Write-Verbose ("Connected to Entra ID via {0} ({1})." -f $backend.ModuleName, $backend.Type)
    }
}
