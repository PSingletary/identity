#Requires -Version 7.4

function Get-AdRootDSE {
<#
.SYNOPSIS
    Gets the rootDSE of the connected domain controller.

.DESCRIPTION
    Returns the decoded rootDSE: defaultNamingContext, schemaNamingContext,
    configurationNamingContext, rootDomainNamingContext, supportedSASLMechanisms,
    domainControllerFunctionality, supportedLDAPVersions, dnsHostName,
    currentTime, and every other attribute the server publishes.

.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Connect-AdDirectory -Domain corp.example.com
    Get-AdRootDSE | Select-Object defaultNamingContext, supportedSASLMechanisms
#>
    [CmdletBinding()]
    [OutputType('IdEntity.AdRootDSE')]
    param(
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entries = @(Invoke-IdEntityLdapSearch -Session $activeSession -Base '' -Filter '(objectClass=*)' -Scope 'Base' -Attributes $null -PageSize 1000 -SizeLimit 0)
        if ($entries.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The server '{0}' returned no rootDSE entry." -f $activeSession.Server) -ErrorId 'IdEntityNoRootDse' -Category ConnectionError -TargetObject $activeSession.Server)
        }
        ConvertFrom-AdSearchResultEntry -Entry $entries[0] -PSTypeName 'IdEntity.AdRootDSE'
    }
}
