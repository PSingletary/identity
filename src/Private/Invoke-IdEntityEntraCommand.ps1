#Requires -Version 7.4

function Invoke-IdEntityEntraCommand {
<#
.SYNOPSIS
    The single execution seam for every Entra cmdlet: resolves the backend
    command, adapts the parameter splat to the loaded SDK's real parameter
    surface, invokes it, and wraps failures in IdEntityGraphException.

.DESCRIPTION
    - $Command is the MICROSOFT GRAPH SDK command name (e.g. 'Get-MgUser');
      with the Microsoft.Entra backend it is translated through the explicit
      name map in Get-IdEntityEntraCommandMap (Get-MgUser -> Get-EntraUser,
      including any required parameter renames such as
      DirectoryObjectId -> MemberId). Unknown Entra command names fail with
      IdEntityEntraCommandNotFound.
    - The command is resolved with Resolve-IdEntityEntraCommand across
      submodule installs (Microsoft.Graph.* / Microsoft.Entra.*), so name
      collisions with IdEntity's own Get-EntraUser (or other modules) can
      never shadow or be shadowed.
    - The splat is filtered against the resolved command's parameters and
      aliases. A parameter that constrains the query (Filter, Search,
      SearchString, ConsistencyLevel) is never dropped silently - a backend
      that does not accept it fails with IdEntityEntraParameterUnsupported
      instead of running an unfiltered query. Other parameters the SDK does
      not accept are dropped with a warning (SEC-05).

    This function is the mock seam for the domain-free unit tests.
#>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)]
        [string]$Command,
        [Parameter()]
        [hashtable]$Parameters = @{}
    )
    process {
        $backend = Get-IdEntityEntraBackend -Import
        $resolution = Resolve-IdEntityEntraCommand -Command $Command -Backend $backend
        if (-not $resolution) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The backend module '{0}' does not expose the command '{1}' (requested as '{2}'). Its SDK version may not support this operation - check Get-Command -Module {0} or update the module." -f $backend.ModuleName, $Command, $Command) -ErrorId 'IdEntityEntraCommandNotFound' -Category ObjectNotFound -TargetObject $Command)
        }
        $resolved = $resolution.Command
        $backendCommand = $resolution.Name
        $parameterMap = $resolution.ParameterMap
        $constrainingParameters = @('Filter', 'Search', 'SearchString', 'ConsistencyLevel')

        # Resolve a splat key against the command's parameter names and aliases.
        $resolveParameterName = {
            param([string]$Name)
            if ($resolved.Parameters.ContainsKey($Name)) {
                return $Name
            }
            foreach ($parameter in $resolved.Parameters.Values) {
                if (@($parameter.Aliases) -contains $Name) {
                    return $Name
                }
            }
            return $null
        }

        # Apply the name map, then adapt the splat: keep only parameters the
        # resolved command accepts (by name or alias).
        $splat = @{}
        foreach ($key in @($Parameters.Keys)) {
            $requestedKey = [string]$key
            $mappedKey = $requestedKey
            if ($parameterMap.ContainsKey($requestedKey)) {
                $mappedKey = [string]$parameterMap[$requestedKey]
                if ($mappedKey -eq '') {
                    # Graph-only concept with no Entra equivalent (dropped by
                    # the explicit name map, not an SDK drift drop).
                    continue
                }
            }
            $boundKey = & $resolveParameterName $mappedKey
            if ($boundKey) {
                $splat[$boundKey] = $Parameters[$key]
                continue
            }
            if ($constrainingParameters -contains $requestedKey -or $constrainingParameters -contains $mappedKey) {
                throw (ConvertTo-IdEntityErrorRecord -Message ("The backend command '{0}' does not accept the query parameter '-{1}'; refusing to run the operation without it (SDK version difference)." -f $backendCommand, $requestedKey) -ErrorId 'IdEntityEntraParameterUnsupported' -Category InvalidArgument -TargetObject $requestedKey)
            }
            # SEC-05: a dropped parameter can silently change what the
            # operation did (e.g. a renamed PasswordProfile after SDK
            # drift) - surface it in default output, not just verbose.
            Write-Warning ("Parameter '-{0}' is not accepted by '{1}'; the operation ran without it (SDK version difference)." -f $requestedKey, $backendCommand)
        }

        try {
            return & $resolved @splat
        }
        catch {
            # Graph SDK v2 raises ErrorResponseException for API errors, but
            # the type literal is only resolvable when the SDK is installed -
            # walk the exception chain by NAME instead.
            $exception = $_.Exception
            $errorResponse = $null
            $walk = $exception
            while ($null -ne $walk) {
                if ($walk.GetType().FullName -like '*ErrorResponseException') { $errorResponse = $walk; break }
                $walk = $walk.InnerException
            }
            $graphException = [IdEntityGraphException]::new(("Microsoft Graph call '{0}' failed: {1}" -f $backendCommand, $exception.Message))
            $graphException.ErrorCode = 'GraphError'
            if ($errorResponse) {
                # ErrorResponseException.Error carries Code / Message / details.
                $errorDetails = $errorResponse.Error
                if ($errorDetails) {
                    if ($errorDetails.PSObject.Properties['Code']) { $graphException.ErrorCode = [string]$errorDetails.Code }
                    if ($errorDetails.PSObject.Properties['Message'] -and $errorDetails.Message) {
                        # Hoist the -f OUT of the ctor argument list: a comma
                        # inside a method call is an argument separator, which
                        # would break the format operation.
                        $message = "Microsoft Graph call '{0}' failed ({1}): {2}" -f $backendCommand, $graphException.ErrorCode, $errorDetails.Message
                        $graphException = [IdEntityGraphException]::new($message)
                        $graphException.ErrorCode = [string]$errorDetails.Code
                    }
                }
                if ($errorResponse.PSObject.Properties['Response'] -and $errorResponse.Response) {
                    try { $graphException.HttpStatusCode = [int]$errorResponse.Response.StatusCode } catch { Write-Verbose 'Could not read the HTTP status from the Graph error response.' }
                }
            }
            throw (ConvertTo-IdEntityErrorRecord -Message $graphException.Message -ErrorId 'IdEntityGraphError' -Category ConnectionError -TargetObject $Command)
        }
    }
}
