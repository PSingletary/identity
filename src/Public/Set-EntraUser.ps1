#Requires -Version 7.4

function Set-EntraUser {
<#
.SYNOPSIS
    Updates an Entra ID user (Update-MgUser via the active backend).

.DESCRIPTION
    Only the parameters actually provided are sent; -OtherProperties merges
    arbitrary additional user attributes (e.g. @{ jobTitle = 'IT'; city = 'Austin' }).

.PARAMETER Identity
    The Entra object this command acts on: a user, group, or service
    principal identified by UPN, displayName, or objectId (GUID).
.PARAMETER DisplayName
    The display name of the new object.
.PARAMETER GivenName
    The Graph givenName property of the user.
.PARAMETER Surname
    The Graph surname property of the user.
.PARAMETER JobTitle
    The Graph jobTitle property of the user.
.PARAMETER Department
    The Graph department property of the user.
.PARAMETER StreetAddress
    The Graph streetAddress property of the user.
.PARAMETER City
    The Graph city property of the user.
.PARAMETER State
    The Graph state property of the user.
.PARAMETER PostalCode
    The Graph postalCode property of the user.
.PARAMETER MobilePhone
    The Graph mobilePhone property of the user.
.PARAMETER AccountEnabled
    Enable or disable the account for sign-in.
.PARAMETER OtherProperties
    Hashtable of additional Graph properties set on the object, for example
    @{ jobTitle = 'Analyst' }.
.EXAMPLE
    Set-EntraUser -Identity jdoe@corp.example.com -DisplayName 'John Q. Doe'
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Identity,
        [string]$DisplayName,
        [string]$GivenName,
        [string]$Surname,
        [string]$JobTitle,
        [string]$Department,
        [string]$StreetAddress,
        [string]$City,
        [string]$State,
        [string]$PostalCode,
        [string]$MobilePhone,
        [bool]$AccountEnabled,
        [hashtable]$OtherProperties
    )
    process {
        $parameters = @{ UserId = $Identity }
        foreach ($pair in @(
                @{ Name = 'DisplayName'; Value = $DisplayName },
                @{ Name = 'GivenName'; Value = $GivenName },
                @{ Name = 'Surname'; Value = $Surname },
                @{ Name = 'JobTitle'; Value = $JobTitle },
                @{ Name = 'Department'; Value = $Department },
                @{ Name = 'StreetAddress'; Value = $StreetAddress },
                @{ Name = 'City'; Value = $City },
                @{ Name = 'State'; Value = $State },
                @{ Name = 'PostalCode'; Value = $PostalCode },
                @{ Name = 'MobilePhone'; Value = $MobilePhone },
                @{ Name = 'AccountEnabled'; Value = $AccountEnabled }
            )) {
            if ($PSBoundParameters.ContainsKey($pair.Name) -and $null -ne $pair.Value) {
                $parameters[$pair.Name] = $pair.Value
            }
        }
        if ($OtherProperties) {
            foreach ($entry in $OtherProperties.GetEnumerator()) {
                $parameters[[string]$entry.Key] = $entry.Value
            }
        }
        if (-not $PSCmdlet.ShouldProcess($Identity, 'update Entra ID user')) { return }
        Invoke-IdEntityEntraCommand -Command 'Update-MgUser' -Parameters $parameters
    }
}
