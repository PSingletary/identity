#Requires -Version 7.4

function Set-AdGroup {
<#
.SYNOPSIS
    Modifies an Active Directory group.

.DESCRIPTION
    Mirrors the RSAT Set-ADGroup attribute-operation parameters (-Add,
    -Replace, -Remove, -Clear), plus -Description / -ManagedBy convenience
    parameters and -GroupScope / -GroupCategory, which recompute groupType
    from the current value (read-modify-write).
.PARAMETER Identity
    The AD object this command acts on: a group for the group cmdlets, the
    account for the user/computer cmdlets. Accepts a Distinguished Name,
    object GUID, SID, or sAMAccountName, resolved the same way as the RSAT
    ActiveDirectory module.
.PARAMETER Add
    Hashtable of multi-valued attributes whose values are appended.
.PARAMETER Replace
    Hashtable of attributes whose values are overwritten (also used for
    single-valued attributes).
.PARAMETER Remove
    Hashtable of multi-valued attributes whose values are removed.
.PARAMETER Clear
    List of attribute names to clear (unset) on the object.
.PARAMETER Description
    The value written to the description attribute.
.PARAMETER ManagedBy
    The group owner, written to the managedBy attribute. Accepts the same
    identity forms as -Identity.
.PARAMETER GroupScope
    DomainLocal, Global, or Universal.
.PARAMETER GroupCategory
    Security or Distribution.
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Set-AdGroup -Identity 'Lab Users' -Description 'Lab access group' -Confirm:$false
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [hashtable]$Add,
        [hashtable]$Replace,
        [hashtable]$Remove,
        [string[]]$Clear,
        [string]$Description,
        [string]$ManagedBy,
        [ValidateSet('DomainLocal', 'Global', 'Universal')]
        [string]$GroupScope,
        [ValidateSet('Security', 'Distribution')]
        [string]$GroupCategory,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $extra = @('groupType')
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity -ClassFilter 'group' -ExtraAttributes $extra
        $dn = [string]$entry.DistinguishedName
        $currentGroupType = $null
        foreach ($attribute in @(Get-IdEntityEntryAttributeList -Entry $entry)) {
            if ($attribute.Name -ieq 'groupType') {
                $currentGroupType = [int](@($attribute.GetValues([string]))[0])
            }
        }

        $modifications = [System.Collections.Generic.List[object]]::new()
        if ($Add) {
            foreach ($entry_ in $Add.GetEnumerator()) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name ([string]$entry_.Key) -Operation 'Add' -Values @($entry_.Value)))
            }
        }
        if ($Replace) {
            foreach ($entry_ in $Replace.GetEnumerator()) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name ([string]$entry_.Key) -Operation 'Replace' -Values @($entry_.Value)))
            }
        }
        if ($Remove) {
            foreach ($entry_ in $Remove.GetEnumerator()) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name ([string]$entry_.Key) -Operation 'Delete' -Values @($entry_.Value)))
            }
        }
        foreach ($attributeName in $Clear) {
            $modifications.Add((ConvertTo-IdEntityLdapModification -Name $attributeName -Operation 'Delete' -Values @()))
        }
        if ($null -ne $currentGroupType -and ($GroupScope -or $GroupCategory)) {
            $newGroupType = $currentGroupType
            if ($GroupScope) {
                $newGroupType = $newGroupType -band (-bnot 14)  # clear scope bits (2|4|8)
                switch ($GroupScope) {
                    'DomainLocal' { $newGroupType = $newGroupType -bor 4 }
                    'Global' { $newGroupType = $newGroupType -bor 2 }
                    'Universal' { $newGroupType = $newGroupType -bor 8 }
                }
            }
            if ($GroupCategory) {
                if ($GroupCategory -eq 'Security') { $newGroupType = $newGroupType -bor 0x80000000 }
                else { $newGroupType = $newGroupType -band (-bnot 0x80000000) }
            }
            if ($newGroupType -ne $currentGroupType) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name 'groupType' -Operation 'Replace' -Values @($newGroupType)))
            }
        }
        foreach ($pair in @(
                @{ Param = 'Description'; Name = 'description'; Value = $Description },
                @{ Param = 'ManagedBy'; Name = 'managedBy'; Value = $ManagedBy }
            )) {
            if ($PSBoundParameters.ContainsKey($pair.Param) -and $null -ne $pair.Value) {
                $modifications.Add((ConvertTo-IdEntityLdapModification -Name $pair.Name -Operation 'Replace' -Values @($pair.Value)))
            }
        }

        if ($modifications.Count -eq 0) {
            Write-Verbose 'Set-AdGroup: no modifications requested.'
            return
        }
        if (-not $PSCmdlet.ShouldProcess($dn, "modify AD group ($($modifications.Count) attribute operation(s))")) { return }
        Invoke-IdEntityLdapModify -Session $activeSession -DistinguishedName $dn -Modifications $modifications.ToArray()
    }
}
