[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('quest', 'link-pcvr')]
    [string]$Platform,

    [Parameter(Mandatory)]
    [string]$ArtifactDirectory
)

$ErrorActionPreference = 'Stop'

if ($env:META_APP_ID -notmatch '^\d+$') {
    throw 'Set the Meta App ID in the META_APP_ID environment variable.'
}
if ([string]::IsNullOrWhiteSpace($env:META_APP_SECRET)) {
    throw 'Set the Meta app credential in the META_APP_SECRET environment secret.'
}
if ([string]::IsNullOrWhiteSpace($env:META_CHANNEL)) {
    throw 'Set META_CHANNEL to a release channel for this app.'
}

$artifact = (Resolve-Path -LiteralPath $ArtifactDirectory).Path
$appArgs = @(
    '--app-id', $env:META_APP_ID,
    '--app-secret', $env:META_APP_SECRET,
    '--channel', $env:META_CHANNEL,
    '--disable-progress-bar'
)

if ($Platform -eq 'quest') {
    $apk = @(Get-ChildItem -LiteralPath $artifact -Filter 'CBFileHub-quest-*.apk' -File)
    if ($apk.Count -ne 1) {
        throw 'The Quest artifact must contain exactly one CBFileHub-quest-*.apk.'
    }
    $version = $apk[0].BaseName.Substring('CBFileHub-quest-'.Length)
    $uploadArgs = @('upload-quest-build') + $appArgs + @('--apk', $apk[0].FullName)
    if ([string]::IsNullOrWhiteSpace($env:META_AGE_GROUP)) {
        Write-Host 'META_AGE_GROUP is unset. Uploading the Quest build as a draft.'
        $uploadArgs += '--draft'
    } elseif ($env:META_AGE_GROUP -cin @('TEENS_AND_ADULTS', 'MIXED_AGES', 'CHILDREN')) {
        $uploadArgs += @('--age-group', $env:META_AGE_GROUP)
    } else {
        throw 'META_AGE_GROUP must be TEENS_AND_ADULTS, MIXED_AGES or CHILDREN.'
    }
} else {
    $version = $env:META_BUILD_VERSION
    if ([string]::IsNullOrWhiteSpace($version)) {
        throw 'The Link PC-VR build did not report a version.'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $artifact 'cb_file_hub.exe') -PathType Leaf)) {
        throw 'The Link PC-VR artifact is missing cb_file_hub.exe.'
    }
    $uploadArgs = @('upload-rift-build') + $appArgs + @(
        '--build-dir', $artifact,
        '--launch-file', 'cb_file_hub.exe',
        '--launch-params=--vr',
        '--version', $version
    )
}

# Public Meta download ID for the Windows OVR Platform Utility.
$uri = 'https://www.oculus.com/download_app/?id=1076686279105243&access_token=OC%7C1076686279105243%7C'
$utility = Join-Path $env:RUNNER_TEMP 'ovr-platform-util.exe'
& curl.exe --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --max-time 120 --output $utility $uri
if ($LASTEXITCODE -ne 0) {
    throw "Could not download the Meta Platform Utility (curl exit $LASTEXITCODE)."
}

$signature = Get-AuthenticodeSignature -LiteralPath $utility
if ($signature.Status -ne 'Valid' -or
    $signature.SignerCertificate.GetNameInfo('SimpleName', $false) -ne 'Meta Platforms, Inc.') {
    throw 'The Platform Utility does not have a valid Meta Platforms signature.'
}

$uploadArgs += @('--notes', "CB File Hub $version")
& $utility @uploadArgs
if ($LASTEXITCODE -ne 0) {
    throw "The Meta Platform Utility exited with code $LASTEXITCODE."
}
