#Requires -Version 7.4

function Get-IdEntityAdObject {
<#
.SYNOPSIS
    Shared core behind Get-AdUser / Get-AdGroup / Get-AdComputer /
    Get-AdOrganizationalUnit / Get-AdObject: builds the search, runs it
    paged, and projects the entries into typed output objects.

.DESCRIPTION
    Exactly one of -Identity, -Filter, -LdapFilter must be given (RSAT
    semantics). -Properties accepts a string array, comma-separated strings,
    and '*' for all attributes. $DefaultProperties is the type's default
    property set (always fetched, always present on the output object).
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$ObjectType,          # IdEntity.AdUser etc. (PSTypeName)
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$ObjectClassFilter,    # 'user', 'group', ... ('' = any)
        [AllowEmptyString()]
        [string]$ObjectCategoryFilter = '',  # 'person', 'group', ... ('' = any)
        [Parameter(Mandatory)]
        [string]$NameAttribute,       # sAMAccountName or name
        [Parameter(Mandatory)]
        [string[]]$DefaultProperties,
        [string[]]$MandatoryAttributes,
        [string]$Identity,
        [string]$Filter,
        [string]$LdapFilter,
        [string[]]$Properties,
        [string]$SearchBase,
        [ValidateSet('Base', 'OneLevel', 'Subtree')]
        [string]$SearchScope = 'Subtree',
        [int]$ResultSetSize = 0,
        [object]$Session
    )
    process {
        if ($Identity -and ($Filter -or $LdapFilter)) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'Do not combine -Identity with -Filter or -LdapFilter; use one of the three.' -ErrorId 'IdEntityIdentityWithFilter' -Category InvalidArgument)
        }
        if (-not $Identity -and -not $Filter -and -not $LdapFilter) {
            throw (ConvertTo-IdEntityErrorRecord -Message 'One of -Identity, -Filter, or -LdapFilter is required.' -ErrorId 'IdEntityIdentityFilterRequired' -Category InvalidArgument)
        }

        $activeSession = Get-IdEntityActiveSession -Session $Session
        $base = $SearchBase
        if (-not $base) {
            $base = Get-IdEntityDefaultNamingContext -Session $activeSession
        }

        # ---- build the LDAP filter -----------------------------------
        $scope = $SearchScope
        if ($Identity) {
            $plan = Get-IdEntityObjectLdapFilter -Identity $Identity -NameAttribute $NameAttribute -Base $base
            if ($plan.Scope -eq 'Base' -and $plan.Filter -eq '(objectClass=*)') {
                # DN identity: search the DN itself.
                $base = $plan.Base
                $scope = 'Base'
                $ldapFilter = '(objectClass=*)'
            }
            else {
                $ldapFilter = $plan.Filter
            }
        }
        elseif ($Filter) {
            $ldapFilter = ConvertTo-IdEntityLdapFilter -Filter $Filter
        }
        else {
            $ldapFilter = $LdapFilter
        }
        $classClauses = ''
        if ($ObjectClassFilter) {
            $classClauses += '(objectClass={0})' -f $ObjectClassFilter
        }
        if ($ObjectCategoryFilter -and -not $Identity) {
            # Identity lookups keep their existing filter shape; identity
            # resolution is handled separately by Get-IdEntityAdObjectDn.
            $escapedCategory = ConvertTo-IdEntityLdapEscapedString -Value $ObjectCategoryFilter
            $classClauses += '(objectCategory={0})' -f $escapedCategory
        }
        if ($classClauses) {
            $ldapFilter = '(&{0}{1})' -f $classClauses, $ldapFilter
        }

        # ---- resolve the attribute list -------------------------------
        # -Properties may be a comma-separated string ('a,b'); '*' = all.
        $requested = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($propertyGroup in $Properties) {
            foreach ($piece in ($propertyGroup -split ',')) {
                $piece = $piece.Trim()
                if ($piece) { [void]$requested.Add($piece) }
            }
        }
        $fetchAll = $requested.Contains('*')
        $attributes = $null
        if (-not $fetchAll) {
            $attributeSet = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
            foreach ($name in @($DefaultProperties) + @($requested)) {
                if ($name) { [void]$attributeSet.Add($name) }
            }
            foreach ($name in $MandatoryAttributes) {
                [void]$attributeSet.Add($name)
            }
            $attributes = @($attributeSet)
        }

        # ---- search + project -----------------------------------------
        $ensure = @($DefaultProperties) + @('Enabled', 'GroupCategory', 'GroupScope') | Where-Object { $_ }
        $emitted = 0
        $entries = Invoke-IdEntityLdapSearch -Session $activeSession -Base $base -Filter $ldapFilter -Scope $scope -Attributes $attributes -PageSize $activeSession.Options.PageSize -SizeLimit $ResultSetSize
        foreach ($entry in $entries) {
            Write-Output (ConvertFrom-AdSearchResultEntry -Entry $entry -PSTypeName $ObjectType -EnsureProperties $ensure)
            $emitted++
        }
        if ($Identity -and $emitted -eq 0) {
            # RSAT semantics: Get-AD* -Identity on a missing object is an error
            # (Cannot find an object with identity), not an empty pipeline.
            throw (ConvertTo-IdEntityErrorRecord -Message ("No {0}object matched identity '{1}'." -f $(if ($ObjectClassFilter) { "$ObjectClassFilter " } else { '' }), $Identity) -ErrorId 'IdEntityObjectNotFound' -Category ObjectNotFound -TargetObject $Identity)
        }
    }
}
