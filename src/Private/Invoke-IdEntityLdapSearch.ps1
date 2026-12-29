#Requires -Version 7.4

function Invoke-IdEntityLdapSearch {
<#
.SYNOPSIS
    Runs a paged LDAP search (PageResultRequestControl) and emits the
    SearchResultEntry objects, following the paging cookie across pages.

.DESCRIPTION
    - Attributes: pass $null for all attributes, or a list.
    - SizeLimit: 0 = unlimited; otherwise the search stops locally after that
      many entries and writes a single warning when more results exist. The
      request's server SizeLimit is never set (a client-side cap truncates
      instead of letting the server fail the search with sizeLimitExceeded).
    - Servers that ignore the paging control are handled gracefully (single
      page).

    NOTE: the paging response control is detected by duck typing (an object
    with a Cookie property), so unit tests can substitute fake responses.
#>
    [CmdletBinding()]
    [OutputType([object])]
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Session,
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Base,
        [Parameter(Mandatory)]
        [AllowEmptyString()]
        [string]$Filter,
        [Parameter(Mandatory)]
        [ValidateSet('Base', 'OneLevel', 'Subtree')]
        [string]$Scope,
        [object]$Attributes,
        [int]$PageSize = 1000,
        [int]$SizeLimit = 0
    )
    process {
        # Coerce the attribute list to string[]: SearchRequest has one
        # string[] constructor overload, and PowerShell passes a dynamically
        # built object[] (e.g. @($hashSet)) as ONE attribute whose value is the
        # array's string join (observed against Samba: Attributes.Count = 1),
        # so the server returns no requested attributes.
        $attributeList = $null
        if ($null -ne $Attributes) { $attributeList = [string[]]@($Attributes) }
        $request = [System.DirectoryServices.Protocols.SearchRequest]::new(
            $Base, $Filter, [System.DirectoryServices.Protocols.SearchScope]::$Scope, $attributeList)
        $pageControl = [System.DirectoryServices.Protocols.PageResultRequestControl]::new($PageSize)
        [void]$request.Controls.Add($pageControl)

        $emitted = 0
        $pages = 0
        while ($true) {
            $response = Invoke-IdEntityLdapRequest -Session $Session -Request $request
            $pages++
            $entries = @($response.Entries)
            for ($index = 0; $index -lt $entries.Count; $index++) {
                Write-Output $entries[$index]
                $emitted++
                if ($SizeLimit -gt 0 -and $emitted -ge $SizeLimit) {
                    $pageResponse = $response.Controls | Where-Object { $null -ne $_.PSObject.Properties['Cookie'] } | Select-Object -First 1
                    $hasMore = ($index + 1) -lt $entries.Count
                    if (-not $hasMore -and $pageResponse) {
                        $hasMore = @($pageResponse.Cookie).Count -gt 0
                    }
                    if ($hasMore) {
                        Write-Warning ("The search returned more than {0} matching object(s); results are truncated at -ResultSetSize {0}. Raise -ResultSetSize or narrow the filter." -f $SizeLimit)
                    }
                    return
                }
            }
            $pageResponse = $response.Controls | Where-Object { $null -ne $_.PSObject.Properties['Cookie'] } | Select-Object -First 1
            if (-not $pageResponse) {
                # Server does not support paging: a single page contained everything.
                Write-Verbose 'Server returned no paging control; treating the search as complete.'
                return
            }
            $cookie = @($pageResponse.Cookie)
            if ($cookie.Count -eq 0) {
                return
            }
            $pageControl.Cookie = $cookie
            Write-Verbose ("Paged search: fetched page {0} ({1} entries so far)." -f $pages, $emitted)
        }
    }
}
