<#
.SYNOPSIS
    Cleans and validates a dev build version. Used by createDevBuild.bat and
    the dev-build GitHub workflow so both apply the same rules.

.DESCRIPTION
    Accepted input (examples):
        1.4.0                          -> 1.4.0
        1.4.0-dev.2                    -> 1.4.0-dev.2
        2026.12.01.0623                -> 2026.12.01.0623
        v1.4.0                         -> 1.4.0             ("v" prefix dropped)
        ENT_B1_Cockpit 2026.12.01.0623 -> 2026.12.01.0623   (project-name prefix dropped)

    Prints ONE line on success:  "<version> <npmVersion>"
        version     cleaned version: shown in the UI, version.json, installer
                    name and release tag
        npmVersion  strict semver for package.json (npm rejects anything else):
                    leading zeros removed, a 4th number becomes a prerelease id
                    e.g. 2026.12.01.0623 -> 2026.12.1-623

    On invalid input: message on stderr, nothing on stdout, exit code 1.

.EXAMPLE
    Resolve-BuildVersion.ps1 -Version "ENT_B1_Cockpit 2026.12.01.0623" -Project ENT_B1_Cockpit
#>
param(
    # Defaults to env vars so cmd never has to quote user input on a command line.
    [string]$Version = $env:BUILD_VERSION_RAW,
    [string]$Project = $env:PROJECT
)

$ErrorActionPreference = 'Stop'

function Stop-Invalid([string]$Message) {
    [Console]::Error.WriteLine("[ERROR] $Message")
    exit 1
}

# Remove leading zeros from a numeric identifier ("0623" -> "623", "00" -> "0").
function ConvertTo-SemverId([string]$Id) {
    if ($Id -match '\A\d+\z') {
        $t = $Id.TrimStart('0')
        if ($t) { return $t } else { return '0' }
    }
    return $Id
}

$v = "$Version".Trim()

# Drop an optional "<Project>" prefix (e.g. "ENT_B1_Cockpit 1.2.3") and a "v" prefix.
if ($Project -and $v.StartsWith($Project, [StringComparison]::OrdinalIgnoreCase)) {
    $v = $v.Substring($Project.Length).TrimStart(' ', '-', '_')
}
$v = $v -replace '\A[vV](?=\d)', ''

$m = [regex]::Match($v, '\A(\d+)\.(\d+)\.(\d+)(?:\.(\d+))?(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?\z')
if (-not $m.Success) {
    Stop-Invalid ("Invalid build version '$Version'. Expected MAJOR.MINOR.PATCH[.BUILD][-prerelease], " +
                  "e.g. 1.4.0, 1.4.0-dev.2 or 2026.12.01.0623")
}

$core = @(1, 2, 3 | ForEach-Object { ConvertTo-SemverId $m.Groups[$_].Value }) -join '.'

$pre = @()
if ($m.Groups[4].Success) { $pre += ConvertTo-SemverId $m.Groups[4].Value }
if ($m.Groups[5].Success) { $pre += $m.Groups[5].Value -split '\.' | ForEach-Object { ConvertTo-SemverId $_ } }

$npmVersion = if ($pre.Count) { "$core-$($pre -join '.')" } else { $core }

Write-Output "$v $npmVersion"
exit 0   # explicit, so callers can rely on $LASTEXITCODE
