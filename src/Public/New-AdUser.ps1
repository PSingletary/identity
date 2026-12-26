#Requires -Version 7.4

function New-AdUser {
<#
.SYNOPSIS
    Creates an Active Directory user.

.DESCRIPTION
    Mirrors RSAT New-ADUser. Without -AccountPassword the account is created
    DISABLED (userAccountControl 514, per AD requirements for passwordless
    creation); with -AccountPassword it is created enabled (512) and the
    password is written as a properly quoted UTF-16LE unicodePwd value.

    -Name becomes the CN; -SamAccountName defaults to -Name; -Path defaults
    to the domain naming context.

.PARAMETER Name
    The common name (CN) / relative distinguished name of the new object.
.PARAMETER SamAccountName
    The pre-Windows-2000 logon name (sAMAccountName). Defaults to Name when
    omitted.
.PARAMETER AccountPassword
    PSCredential whose password becomes the account password. UTF-16LE
    encoded per KB269190 and written only over LDAPS or a Kerberos-sealed
    connection.
.PARAMETER GivenName
    The value written to the givenName attribute.
.PARAMETER Surname
    The value written to the sn attribute.
.PARAMETER DisplayName
    The value written to the displayName attribute.
.PARAMETER Description
    The value written to the description attribute.
.PARAMETER EmailAddress
    The value written to the mail attribute.
.PARAMETER UserPrincipalName
    The value written to the userPrincipalName attribute.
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
    New-AdUser -Name 'John Doe' -SamAccountName jdoe -AccountPassword (Read-Host -AsSecureString) -Path 'OU=Users,DC=corp,DC=example,DC=com'
#>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'Medium')]
    [OutputType('IdEntity.AdUser')]
    param(
        [Parameter(Mandatory, Position = 0)]
        [string]$Name,
        [string]$SamAccountName,
        [securestring]$AccountPassword,
        [string]$GivenName,
        [string]$Surname,
        [string]$DisplayName,
        [string]$Description,
        [string]$EmailAddress,
        [string]$UserPrincipalName,
        [string]$Path,
        [hashtable]$OtherAttributes,
        [object]$Session
    )
    process {
        $activeSession = Get-IdEntityActiveSession -Session $Session
        $targetPath = $Path
        if (-not $targetPath) { $targetPath = Get-IdEntityDefaultNamingContext -Session $activeSession }
        if (-not $SamAccountName) { $SamAccountName = $Name }
        $dn = 'CN=' + (ConvertTo-IdEntityDnValue -Value $Name) + ',' + $targetPath

        $attributes = [System.Collections.Generic.List[System.DirectoryServices.Protocols.DirectoryAttribute]]::new()
        $addAttribute = {
            param([string]$name_, $values_)
            $attribute = [System.DirectoryServices.Protocols.DirectoryAttribute]::new($name_)
            foreach ($value in @($values_)) {
                if ($null -eq $value) { continue }
                if ($value -is [byte[]]) { [void]$attribute.Add([byte[]]$value) }
                elseif ($value -is [int] -or $value -is [long]) { [void]$attribute.Add([string]$value) }
                else { [void]$attribute.Add([string]$value) }
            }
            $attributes.Add($attribute)
        }
        & $addAttribute 'objectClass' @('user')
        & $addAttribute 'sAMAccountName' @($SamAccountName)
        if ($AccountPassword) {
            & $addAttribute 'userAccountControl' @(512)
            # Comma-wrap the byte[] directly (NOT @(,(...)) - the extra @()
            # would unroll the UTF-16LE bytes into individual bytes).
            & $addAttribute 'unicodePwd' (, (ConvertTo-AdUnicodePwd -Password $AccountPassword))
        }
        else {
            & $addAttribute 'userAccountControl' @(514)
        }
        foreach ($pair in @(
                @{ Name = 'givenName'; Value = $GivenName },
                @{ Name = 'sn'; Value = $Surname },
                @{ Name = 'displayName'; Value = $DisplayName },
                @{ Name = 'description'; Value = $Description },
                @{ Name = 'mail'; Value = $EmailAddress },
                @{ Name = 'userPrincipalName'; Value = $UserPrincipalName }
            )) {
            if ($pair.Value) { & $addAttribute $pair.Name @($pair.Value) }
        }
        if ($OtherAttributes) {
            foreach ($entry in $OtherAttributes.GetEnumerator()) {
                & $addAttribute ([string]$entry.Key) @($entry.Value)
            }
        }

        if (-not $PSCmdlet.ShouldProcess($dn, 'create AD user')) { return }
        $request = [System.DirectoryServices.Protocols.AddRequest]::new($dn, $attributes.ToArray())
        $null = Invoke-IdEntityLdapRequest -Session $activeSession -Request $request
        Write-Verbose "Created user '$dn'."
    }
}
