#Requires -Version 7.4

function New-AdComputer {
<#
.SYNOPSIS
    Creates an Active Directory computer account.

.DESCRIPTION
    Mirrors RSAT New-ADComputer: -SamAccountName defaults to '<Name>$',
    userAccountControl 4096 (WORKSTATION_TRUST_ACCOUNT), dNSHostName derived
    from the session's domain (the naming context converted to DNS form) when
    not given.

.PARAMETER Name
    The common name (CN) / relative distinguished name of the new object.
.PARAMETER SamAccountName
    The pre-Windows-2000 logon name (sAMAccountName). Defaults to Name when
    omitted.
.PARAMETER DNSHostName
    The computer's fully qualified domain name, written to the dNSHostName
    attribute.
.PARAMETER Description
    The value written to the description attribute.
.PARAMETER Path
    The Distinguished Name of the OU or container in which the object is
    created.
.PARAMETER OtherAttributes
    Hashtable of raw LDAP attribute names and values written at creation
    time, for example @{ description = 'lab'; objectSid = $byteArray }.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    New-AdComputer -Name 'PC1' -Path 'OU=Computers,DC=corp,DC=example,DC=com'
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('IdEntity.AdComputer')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name,
        [string]$SamAccountName,
        [string]$DNSHostName,
        [string]$Description,
        [string]$Path,
        [hashtable]$OtherAttributes,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $targetPath = $Path
        if (-not $targetPath) { $targetPath = Get-IdEntityDefaultNamingContext -Session $activeSession }
        if (-not $SamAccountName) { $SamAccountName = $Name + '$' }
        if (-not $DNSHostName) {
            # DC=corp,DC=example,DC=com -> corp.example.com
            $domain = (((Get-IdEntityDefaultNamingContext -Session $activeSession) -split ',') -match '^DC=') -replace '^DC=', ''
            $domain = $domain -join '.'
            $DNSHostName = $Name + '.' + $domain
        }
        $dn = 'CN=' + (ConvertTo-IdEntityDnValue -Value $Name) + ',' + $targetPath

        $attributes = [System.Collections.Generic.List[System.DirectoryServices.Protocols.DirectoryAttribute]]::new()
        foreach ($pair in @(
                @{ Name = 'objectClass'; Values = @('computer') },
                @{ Name = 'sAMAccountName'; Values = @($SamAccountName) },
                @{ Name = 'userAccountControl'; Values = @('4096') },
                @{ Name = 'dNSHostName'; Values = @($DNSHostName) }
            )) {
            $attribute = [System.DirectoryServices.Protocols.DirectoryAttribute]::new($pair.Name)
            foreach ($value in $pair.Values) { [void]$attribute.Add([string]$value) }
            $attributes.Add($attribute)
        }
        if ($Description) {
            $attribute = [System.DirectoryServices.Protocols.DirectoryAttribute]::new('description')
            [void]$attribute.Add($Description)
            $attributes.Add($attribute)
        }
        if ($OtherAttributes) {
            foreach ($entry in $OtherAttributes.GetEnumerator()) {
                $attribute = [System.DirectoryServices.Protocols.DirectoryAttribute]::new([string]$entry.Key)
                foreach ($value in @($entry.Value)) { [void]$attribute.Add([string]$value) }
                $attributes.Add($attribute)
            }
        }

        if (-not $PSCmdlet.ShouldProcess($dn, 'create AD computer')) { return }
        $request = [System.DirectoryServices.Protocols.AddRequest]::new($dn, $attributes.ToArray())
        $null = Invoke-IdEntityLdapRequest -Session $activeSession -Request $request
        Write-Verbose "Created computer '$dn'."
    }
}
