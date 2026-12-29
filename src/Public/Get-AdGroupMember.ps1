#Requires -Version 7.4

function Get-AdGroupMember {
<#
.SYNOPSIS
    Gets the members of an Active Directory group.

.DESCRIPTION
    Semantics mirror the RSAT Get-ADGroupMember cmdlet:

      - Default: the direct members (the 'member' attribute), retrieved with
        full ranged support for groups larger than the 1500-value server
        range limit ('member;range=0-1499' chunks are followed automatically).
      - -Recursive: all transitive members, flattened (groups are not
        returned), using the LDAP_MATCHING_RULE_TRANSITIVE_EVAL rule
        (1.2.840.113556.1.4.1941).

    Members are returned as typed objects (IdEntity.AdUser / AdGroup /
    AdComputer) with Name, SamAccountName, DistinguishedName, ObjectClass,
    ObjectGUID, ObjectSID.

    -Identity must resolve to exactly one group: no match throws
    IdEntityGroupNotFound, several matches throw IdEntityAmbiguousIdentity
    (listing the candidate group DNs), and a distinguished name that names a
    non-group object throws IdEntityObjectTypeMismatch.

.PARAMETER Identity
    The AD group whose members are listed. Accepts a Distinguished Name,
    GUID, SID, or sAMAccountName.
.PARAMETER Recursive
    Expand nested group membership transitively using the LDAP
    matching-rule-in-chain control (OID 1.2.840.113556.1.4.1941).
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Get-AdGroupMember -Identity 'Domain Admins'

.EXAMPLE
    Get-AdGroupMember -Identity 'Lab Users' -Recursive
#>
    [CmdletBinding()]
    [OutputType('IdEntity.AdUser', 'IdEntity.AdGroup', 'IdEntity.AdComputer', 'IdEntity.AdObject')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [switch]$Recursive,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $base = Get-IdEntityDefaultNamingContext -Session $activeSession

        # Resolve the group first.
        $groupPlan = Get-IdEntityObjectLdapFilter -Identity $Identity -NameAttribute 'sAMAccountName' -Base $base
        $groupScope = $groupPlan.Scope
        $groupFilter = $groupPlan.Filter
        if ($groupFilter -eq '(objectClass=*)') {
            # DN identity: base search on the DN itself.
            $groupBase = $groupPlan.Base
            $groupFilter = '(objectClass=group)'
        }
        else {
            $groupBase = $base
            $groupFilter = '(&(objectClass=group)' + $groupFilter + ')'
        }
        $groupEntries = @(Invoke-IdEntityLdapSearch -Session $activeSession -Base $groupBase -Filter $groupFilter -Scope $groupScope -Attributes @('distinguishedName', 'objectClass', 'objectCategory') -PageSize 1000 -SizeLimit 0)
        if ($groupEntries.Count -eq 0) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("No group matched identity '{0}'." -f $Identity) -ErrorId 'IdEntityGroupNotFound' -Category ObjectNotFound -TargetObject $Identity)
        }
        if ($groupEntries.Count -gt 1) {
            $matchedDns = @($groupEntries | ForEach-Object { [string]$_.DistinguishedName })
            $listedDns = if ($matchedDns.Count -le 5) { $matchedDns } else { @($matchedDns[0..4]) + ("(and {0} more)" -f ($matchedDns.Count - 5)) }
            throw (ConvertTo-IdEntityErrorRecord -Message ("Identity '{0}' matched {1} groups; exactly one group is required. Matching distinguished names: {2}. Pass a distinguished name, objectGUID, or objectSID to disambiguate." -f $Identity, $groupEntries.Count, ($listedDns -join '; ')) -ErrorId 'IdEntityAmbiguousIdentity' -Category InvalidArgument -TargetObject $Identity)
        }
        if ($groupPlan.Scope -eq 'Base' -and $groupPlan.Filter -eq '(objectClass=*)') {
            $hasClassMetadata = $false
            $groupEntryAttributes = @()
            if ($null -ne $groupEntries[0].PSObject.Properties['Attributes']) { $groupEntryAttributes = @($groupEntries[0].Attributes) }
            foreach ($attribute in $groupEntryAttributes) {
                if ($null -ne $attribute -and $null -ne $attribute.PSObject.Properties['Name'] -and ([string]$attribute.Name -iin @('objectClass', 'objectCategory'))) {
                    $hasClassMetadata = $true
                }
            }
            if ($hasClassMetadata -and -not (Test-IdEntityObjectClass -Entry $groupEntries[0] -ClassName 'group')) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("Identity '{0}' is not of class 'group'." -f $Identity) -ErrorId 'IdEntityObjectTypeMismatch' -Category InvalidType -TargetObject $Identity)
            }
        }
        $groupDn = [string]$groupEntries[0].DistinguishedName
        $escapedDn = ConvertTo-IdEntityLdapEscapedString -Value $groupDn
        $memberAttributes = @('name', 'sAMAccountName', 'objectClass', 'objectGuid', 'objectSid', 'userAccountControl', 'groupType')

        if ($Recursive) {
            # Transitive expansion; groups are flattened away (RSAT behavior).
            $filter = '(&(memberOf:1.2.840.113556.1.4.1941:=' + $escapedDn + ')(!(objectClass=group)))'
            $entries = Invoke-IdEntityLdapSearch -Session $activeSession -Base $base -Filter $filter -Scope 'Subtree' -Attributes $memberAttributes -PageSize $activeSession.Options.PageSize -SizeLimit 0
        }
        else {
            # Direct members with ranged retrieval for >1500-member groups.
            $memberDns = @(Get-IdEntityRangedAttribute -Session $activeSession -DistinguishedName $groupDn -Attribute 'member')
            if ($memberDns.Count -eq 0) { return }
            # Resolve the DNs in batches of 100 with (|dn|dn|...) filters.
            $entries = @()
            for ($offset = 0; $offset -lt $memberDns.Count; $offset += 100) {
                $batch = @($memberDns[$offset..([System.Math]::Min($offset + 99, $memberDns.Count - 1))])
                $dnFilter = '(|' + (($batch | ForEach-Object { '(distinguishedName=' + (ConvertTo-IdEntityLdapEscapedString -Value $_) + ')' }) -join '') + ')'
                $batchEntries = @(Invoke-IdEntityLdapSearch -Session $activeSession -Base $base -Filter $dnFilter -Scope 'Subtree' -Attributes $memberAttributes -PageSize $activeSession.Options.PageSize -SizeLimit 0)
                $entries += $batchEntries
            }
        }
        foreach ($entry in $entries) {
            Write-Output (ConvertFrom-AdSearchResultEntry -Entry $entry -PSTypeName 'IdEntity.AdObject' -InferTypeFromObjectClass)
        }
    }
}
