#Requires -Version 7.4
<#
.SYNOPSIS
    Runs the IdEntity Pester test suite.

.DESCRIPTION
    By default only the domain-free unit tests under tests/Unit run (they must
    pass with no domain controller, no Graph connection, and no optional
    Microsoft.Graph / Microsoft.Entra modules).

    -Integration adds tests/Integration, which are tagged 'Integration' and
    gated behind environment variables (IDENTITY_TEST_DC,
    IDENTITY_TEST_USER, IDENTITY_TEST_PASSWORD - see
    tests/Integration/README.md). Without those variables the integration
    tests skip themselves.

    The process exit code equals the number of failed tests plus the number
    of failed containers (a file that errors during discovery must fail the
    run), so CI can fail a step on any non-zero value.
#>
[CmdletBinding()]
param(
    [string]$ModulePath = (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'src/IdEntity.psd1'),
    [switch]$Integration
)
Set-StrictMode -Version Latest

if (-not (Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -ge [version]'5.0' })) {
    throw 'Pester 5.x is required: Install-Module Pester -Scope CurrentUser -Force'
}

$configuration = New-PesterConfiguration @{
    Run    = @{
        Path     = (Join-Path -Path $PSScriptRoot -ChildPath 'Unit')
        PassThru = $true
        Exit     = $false
    }
    Output = @{ Verbosity = 'Detailed' }
}

if ($Integration) {
    # -Integration must never degrade into a green run with the integration
    # file skipped: require its harness variables up front and fail loudly.
    # @() is required: under Set-StrictMode an empty or single-item pipeline
    # result has no .Count property, which turns "nothing missing" into a
    # PropertyNotFoundException and a one-item result into $null.Count.
    $missingVariables = @(@('IDENTITY_TEST_DC', 'IDENTITY_TEST_USER', 'IDENTITY_TEST_PASSWORD') |
        Where-Object { [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($_)) })
    if ($missingVariables.Count -gt 0) {
        throw ("-Integration requires IDENTITY_TEST_DC, IDENTITY_TEST_USER and IDENTITY_TEST_PASSWORD (missing: {0}); refusing to skip the integration suite silently." -f ($missingVariables -join ', '))
    }
    if ($IsLinux -and $env:IDENTITY_TEST_LDAPS_TRUSTED -ne '1') {
        throw 'On Linux, -Integration requires IDENTITY_TEST_LDAPS_TRUSTED=1 (trust the harness CA first); refusing to skip the LDAPS integration tests silently.'
    }
    $configuration.Run.Path = $PSScriptRoot
    $configuration.Filter.ExcludeTag = @()
}
else {
    $configuration.Filter.ExcludeTag = @('Integration')
}

$result = Invoke-Pester -Configuration $configuration
# A container that fails DISCOVERY (e.g. a parse error in a test file)
# reports FailedCount 0 - include container failures in the exit code so
# CI does not treat a broken container as green.
$containerFailures = 0
if ($result.PSObject.Properties['FailedContainersCount']) {
    $containerFailures = [int]$result.FailedContainersCount
}
if ($Integration) {
    $integrationTestsRun = @($result.Tests | Where-Object {
            $_.Result -in @('Passed', 'Failed') -and [string]$_.ExpandedPath -match '^AdDirectory integration against Samba AD DC'
        })
    if ($integrationTestsRun.Count -eq 0) {
        throw 'The -Integration run executed zero tests from AdDirectory.Integration.Tests.ps1; refusing a silent skip.'
    }
}
$summary = 'Tests: {0} passed, {1} failed, {2} skipped; containers failed: {3}.' -f $result.PassedCount, $result.FailedCount, $result.SkippedCount, $containerFailures
Write-Information -MessageData $summary
exit ($result.FailedCount + $containerFailures)
