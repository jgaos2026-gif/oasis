# Shared source/destination guard for Windows and cross-platform PowerShell.
# Paths are compared case-insensitively to preserve Windows safety semantics.
function Assert-InstallPathDoesNotOverlapSource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$InstallPath,
        [Parameter(Mandatory)][string]$SourcePath
    )

    $target = [IO.Path]::GetFullPath($InstallPath).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $source = [IO.Path]::GetFullPath($SourcePath).TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
    $separator = [IO.Path]::DirectorySeparatorChar
    $comparison = [StringComparison]::OrdinalIgnoreCase

    $same = [string]::Equals($target, $source, $comparison)
    $targetInsideSource = $target.StartsWith($source.TrimEnd('\','/') + $separator, $comparison)
    $sourceInsideTarget = $source.StartsWith($target.TrimEnd('\','/') + $separator, $comparison)

    if ($same -or $targetInsideSource -or $sourceInsideTarget) {
        throw "Install target overlaps the source checkout. Source='$source'; target='$target'. Choose a separate sibling directory. No files were changed."
    }

    return $target
}
