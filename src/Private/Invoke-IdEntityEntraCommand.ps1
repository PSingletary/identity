#Requires -Version 7.4

function Invoke-IdEntityEntraCommand {
<#
.SYNOPSIS
    The single execution seam for every Entra cmdlet: resolves the backend
    command, adapts the parameter splat to the loaded SDK's real parameter
    surface, invokes it, and wraps failures in IdEntityGraphException.

.DESCRIPTION
    - $Command is the MICROSOFT GRAPH SDK command name (e.g. 'Get-MgUser');
      with the Microsoft.Entra backend it is translated by the naming rule
      '-Mg' -> '-Entra' (Get-MgUser -> Get-EntraUser).
    - The splat is filtered against the resolved command's parameters, so
      parameter drift between SDK versions degrades gracefully (dropped with
      a verbose message) instead of erroring.
    - The command is resolved explicitly within the backend module
      (Get-Command -Module), so name collisions with IdEntity's own
      Get-EntraUser (or other modules) can never shadow or be shadowed.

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
        $backendCommand = $Command
        if ($backend.Type -eq 'Entra') {
            $backendCommand = $Command -replace '-Mg', '-Entra'
        }
        $resolved = Get-Command -Name $backendCommand -Module $backend.ModuleName -ErrorAction SilentlyContinue
        if (-not $resolved) {
            throw (ConvertTo-IdEntityErrorRecord -Message ("The backend module '{0}' does not expose the command '{1}' (requested as '{2}'). Its SDK version may not support this operation - check Get-Command -Module {0} or update the module." -f $backend.ModuleName, $backendCommand, $Command) -ErrorId 'IdEntityEntraCommandNotFound' -Category ObjectNotFound -TargetObject $Command)
        }

        # Adapt the splat: keep only parameters the resolved command accepts.
        $splat = @{}
        foreach ($key in @($Parameters.Keys)) {
            if ($resolved.Parameters.ContainsKey([string]$key)) {
                $splat[$key] = $Parameters[$key]
            }
            else {
                # SEC-05: a dropped parameter can silently change what the
                # operation did (e.g. a renamed PasswordProfile after SDK
                # drift) - surface it in default output, not just verbose.
                Write-Warning ("Parameter '-{0}' is not accepted by '{1}'; the operation ran without it (SDK version difference)." -f $key, $backendCommand)
            }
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
