#Requires -Version 7.4

function Set-AdObject {
<#
.SYNOPSIS
    Modifies any Active Directory object's attributes.

.DESCRIPTION
    Mirrors the RSAT Set-ADObject attribute-operation parameters: -Add,
    -Replace, -Remove (delete specific values), and -Clear (delete entire
    attributes).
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
.PARAMETER Session
    The IdEntity AD session to run against. Omit to use the current default
    session (see Connect-AdDirectory).
.EXAMPLE
    Set-AdObject -Identity 'CN=Stale Contact,DC=corp,DC=example,DC=com' -Replace @{ description = 'archived' } -Confirm:$false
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
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $entry = Get-IdEntityAdObjectDn -Session $activeSession -Identity $Identity
        $dn = [string]$entry.DistinguishedName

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
        if ($PSBoundParameters.ContainsKey('Description') -and $null -ne $Description) {
            $modifications.Add((ConvertTo-IdEntityLdapModification -Name 'description' -Operation 'Replace' -Values @($Description)))
        }

        if ($modifications.Count -eq 0) {
            Write-Verbose 'Set-AdObject: no modifications requested.'
            return
        }
        if (-not $PSCmdlet.ShouldProcess($dn, "modify AD object ($($modifications.Count) attribute operation(s))")) { return }
        Invoke-IdEntityLdapModify -Session $activeSession -DistinguishedName $dn -Modifications $modifications.ToArray()
    }
}
