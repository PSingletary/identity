#Requires -Version 7.4

function Get-IdEntityEntryAttributeList {
<#
.SYNOPSIS
    Returns the attribute objects of an LDAP SearchResultEntry (or a test fake)
    as a flat list.

.DESCRIPTION
    A real System.DirectoryServices.Protocols.SearchResultEntry exposes
    Attributes as a SearchResultAttributeCollection, which implements
    IDictionary. PowerShell does not enumerate IDictionary instances in
    foreach / array sub-expressions: the collection comes back as one object,
    so `foreach ($a in $entry.Attributes) { $a.Name; $a.GetValues(...) }`
    fails with "SearchResultAttributeCollection does not contain a method
    named 'GetValues'". Unit-test fakes expose Attributes as a plain array of
    duck-typed attribute objects instead. This helper normalises both shapes
    to an array of attribute objects.
#>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory)]
        [object]$Entry
    )
    process {
        if ($null -eq $Entry -or $null -eq $Entry.PSObject.Properties['Attributes']) { return }
        $raw = $Entry.Attributes
        if ($null -eq $raw) { return }
        if ($raw -is [System.Collections.IDictionary]) {
            # The PowerShell ETS adapter for SearchResultAttributeCollection
            # does not expose the dictionary values directly; walk the real
            # IDictionaryEnumerator instead.
            $enumerator = $raw.GetEnumerator()
            # Unary comma: DirectoryAttribute is itself enumerable, so a plain
            # Write-Output would unroll it into its raw values (byte[]/string).
            # (Write-Output -NoEnumerate would wrap a PSCustomObject test fake
            # in a List<object>, so that is not used here.)
            while ($enumerator.MoveNext()) { , $enumerator.Value }
            return
        }
        foreach ($value in @($raw)) { , $value }
    }
}
