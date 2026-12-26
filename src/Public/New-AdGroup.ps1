#Requires -Version 7.4

function New-AdGroup {
<#
.SYNOPSIS
    Creates an Active Directory group.

.DESCRIPTION
    Mirrors RSAT New-ADGroup: -GroupScope (Global default) and -GroupCategory
    (Security default) are combined into the groupType attribute value;
    -SamAccountName defaults to -Name; -Path defaults to the domain naming
    context; -OtherAttributes adds raw attributes.

.PARAMETER Name
    The common name (CN) / relative distinguished name of the new object.
.PARAMETER SamAccountName
    The pre-Windows-2000 logon name (sAMAccountName). Defaults to Name when
    omitted.
.PARAMETER GroupScope
    DomainLocal, Global, or Universal.
.PARAMETER GroupCategory
    Security or Distribution.
.PARAMETER Description
    The value written to the description attribute.
.PARAMETER Path
    The Distinguished Name of the OU or container in which the object is
    created.
.PARAMETER Members
    Initial members added to the group right after creation: Distinguished
    Names, sAMAccountNames, SIDs, or GUIDs.
.PARAMETER OtherAttributes
    Hashtable of raw LDAP attribute names and values written at creation
    time, for example @{ description = 'lab'; objectSid = $byteArray }.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    New-AdGroup -Name 'Lab Users' -GroupScope Global -GroupCategory Security
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('IdEntity.AdGroup')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name,
        [string]$SamAccountName,
        [ValidateSet('DomainLocal', 'Global', 'Universal')]
        [string]$GroupScope = 'Global',
        [ValidateSet('Security', 'Distribution')]
        [string]$GroupCategory = 'Security',
        [string]$Description,
        [string]$Path,
        [string[]]$Members,
        [hashtable]$OtherAttributes,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $targetPath = $Path
        if (-not $targetPath) { $targetPath = Get-IdEntityDefaultNamingContext -Session $activeSession }
        if (-not $SamAccountName) { $SamAccountName = $Name }
        $dn = 'CN=' + (ConvertTo-IdEntityDnValue -Value $Name) + ',' + $targetPath

        $groupType = 0
        switch ($GroupScope) {
            'DomainLocal' { $groupType = 4 }
            'Global' { $groupType = 2 }
            'Universal' { $groupType = 8 }
        }
        if ($GroupCategory -eq 'Security') { $groupType = $groupType -bor 0x80000000 }

        $attributes = [System.Collections.Generic.List[System.DirectoryServices.Protocols.DirectoryAttribute]]::new()
        foreach ($pair in @(
                @{ Name = 'objectClass'; Values = @('group') },
                @{ Name = 'sAMAccountName'; Values = @($SamAccountName) },
                @{ Name = 'groupType'; Values = @([string]$groupType) }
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

        if (-not $PSCmdlet.ShouldProcess($dn, 'create AD group')) { return }
        $request = [System.DirectoryServices.Protocols.AddRequest]::new($dn, $attributes.ToArray())
        $null = Invoke-IdEntityLdapRequest -Session $activeSession -Request $request
        Write-Verbose "Created group '$dn'."

        if ($Members) {
            Add-AdGroupMember -Identity $dn -Members $Members -Session $activeSession -Confirm:$false
        }
    }
}
