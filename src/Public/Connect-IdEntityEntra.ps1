#Requires -Version 7.4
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

    The parameter splat is adapted to whatever the loaded SDK version
    accepts (unsupported parameters are skipped with a verbose message), so
    SDK parameter drift between versions does not break this cmdlet.

    If no backend module is installed, you are offered an interactive
    install (the AD half of IdEntity works without either module).

.EXAMPLE
    Connect-IdEntityEntra -Scopes User.ReadWrite.All, Group.ReadWrite.All

.EXAMPLE
    Connect-IdEntityEntra -AppOnly -TenantId $tid -ClientId $cid -CertificateThumbprint $thumb

.EXAMPLE
    Connect-IdEntityEntra -UseEntraModule -Scopes User.Read.All
#>
function Connect-IdEntityEntra {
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

        $connectCommand = if ($backend.Type -eq 'Entra') { 'Connect-Entra' } else { 'Connect-MgGraph' }
        $resolved = Get-Command -Name $connectCommand -Module $backend.ModuleName -ErrorAction SilentlyContinue
        if (-not $resolved) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The backend module '{0}' does not expose '{1}'." -f $backend.ModuleName, $connectCommand) -ErrorId 'IdEntityEntraCommandNotFound' -Category ObjectNotFound -TargetObject $connectCommand)
        }

        $splat = @{}
        if ($Scopes) { $splat['Scopes'] = $Scopes }
        if ($UseDeviceCode) { $splat['UseDeviceAuthentication'] = $true }
        if ($ClientId) { $splat['ClientId'] = $ClientId }
        if ($TenantId) { $splat['TenantId'] = $TenantId }
        if ($CertificateThumbprint) { $splat['CertificateThumbprint'] = $CertificateThumbprint }
        if ($ClientSecret) {
            $splat['ClientSecretCredential'] = [pscredential]::new('client', $ClientSecret)
        }
        if ($Environment -and $Environment -ne 'Global') { $splat['Environment'] = $Environment }
        if ($NoWelcome) { $splat['NoWelcome'] = $true }

        # Adapt the splat to the loaded SDK's parameter surface.
        $adapted = @{}
        foreach ($key in @($splat.Keys)) {
            if ($resolved.Parameters.ContainsKey([string]$key)) {
                $adapted[$key] = $splat[$key]
            }
            else {
                Write-Verbose ("Parameter '-{0}' is not accepted by '{1}'; skipping (SDK version difference)." -f $key, $connectCommand)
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
