#Requires -Version 7.4

function Invoke-IdEntityLdapSearch {
<#
.SYNOPSIS
    Runs a paged LDAP search (PageResultRequestControl) and emits the
    SearchResultEntry objects, following the paging cookie across pages.

.DESCRIPTION
    - Attributes: pass $null for all attributes, or a list.
    - SizeLimit: 0 = unlimited; otherwise the search stops after that many
      entries (local enforcement + server SizeLimit).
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
        $request = [System.DirectoryServices.Protocols.SearchRequest]::new(
            $Base, $Filter, [System.DirectoryServices.Protocols.SearchScope]::$Scope, $Attributes)
        if ($SizeLimit -gt 0) {
            $request.SizeLimit = $SizeLimit
        }
        $pageControl = [System.DirectoryServices.Protocols.PageResultRequestControl]::new($PageSize)
        [void]$request.Controls.Add($pageControl)

        $emitted = 0
        $pages = 0
        while ($true) {
            $response = Invoke-IdEntityLdapRequest -Session $Session -Request $request
            $pages++
            $entries = @($response.Entries)
            foreach ($entry in $entries) {
                Write-Output $entry
                $emitted++
                if ($SizeLimit -gt 0 -and $emitted -ge $SizeLimit) {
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
