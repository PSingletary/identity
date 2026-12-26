#Requires -Version 7.4

function New-AdOrganizationalUnit {
<#
.SYNOPSIS
    Creates an Active Directory organizational unit.

.PARAMETER Name
    The common name (CN) / relative distinguished name of the new object.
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
    New-AdOrganizationalUnit -Name 'Lab' -Path 'DC=corp,DC=example,DC=com' -Description 'Lab machines'
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('IdEntity.AdOrganizationalUnit')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name,
        [string]$Description,
        [string]$Path,
        [hashtable]$OtherAttributes,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $targetPath = $Path
        if (-not $targetPath) { $targetPath = Get-IdEntityDefaultNamingContext -Session $activeSession }
        $dn = 'OU=' + (ConvertTo-IdEntityDnValue -Value $Name) + ',' + $targetPath

        $attributes = [System.Collections.Generic.List[System.DirectoryServices.Protocols.DirectoryAttribute]]::new()
        $classAttribute = [System.DirectoryServices.Protocols.DirectoryAttribute]::new('objectClass')
        [void]$classAttribute.Add('organizationalUnit')
        $attributes.Add($classAttribute)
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

        if (-not $PSCmdlet.ShouldProcess($dn, 'create AD organizational unit')) { return }
        $request = [System.DirectoryServices.Protocols.AddRequest]::new($dn, $attributes.ToArray())
        $null = Invoke-IdEntityLdapRequest -Session $activeSession -Request $request
        Write-Verbose "Created organizational unit '$dn'."
    }
}
