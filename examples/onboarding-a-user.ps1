<#
.SYNOPSIS
    End-to-end onboarding: create a user, set a password, add to a group.

.DESCRIPTION
    Run after Connect-AdDirectory (LDAPS recommended; the password set
    requires a confidential channel).
#>
param(
    [Parameter(Mandatory)]
    [string]$SamAccountName,
    [Parameter(Mandatory)]
    [string]$DisplayName,
    [Parameter(Mandatory)]
    [securestring]$InitialPassword,
    [string]$Path = 'OU=Users,DC=corp,DC=example,DC=com',
    [string]$Group = 'Lab Users'
)

$upn = "$SamAccountName@corp.example.com"

New-AdUser -Name $DisplayName -SamAccountName $SamAccountName `
    -UserPrincipalName $upn -Path $Path -AccountPassword $InitialPassword

Set-AdAccountPassword -Identity $SamAccountName -New $InitialPassword
Add-AdGroupMember -Identity $Group -Members $SamAccountName

Get-AdUser -Identity $SamAccountName
