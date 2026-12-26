#Requires -Version 7.4
<#
.SYNOPSIS
    Modifies an Active Directory group.

.DESCRIPTION
    Mirrors the RSAT Set-ADGroup attribute-operation parameters (-Add,
    -Replace, -Remove, -Clear), plus -Description / -ManagedBy convenience
    parameters and -GroupScope / -GroupCategory, which recompute groupType
    from the current value (read-modify-write).
.EXAMPLE
    Set-AdGroup -Identity 'Lab Users' -Description 'Lab access group' -Confirm:$false
#>
function Set-AdGroup {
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
        foreach ($attribute in $entry.Attributes) {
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
