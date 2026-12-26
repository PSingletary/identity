#Requires -Version 7.4
<#
.SYNOPSIS
    Modifies any Active Directory object's attributes.

.DESCRIPTION
    Mirrors the RSAT Set-ADObject attribute-operation parameters: -Add,
    -Replace, -Remove (delete specific values), and -Clear (delete entire
    attributes).
.EXAMPLE
    Set-AdObject -Identity 'CN=Stale Contact,DC=corp,DC=example,DC=com' -Replace @{ description = 'archived' } -Confirm:$false
#>
function Set-AdObject {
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
