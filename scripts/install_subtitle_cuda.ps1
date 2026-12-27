# Optional NVIDIA runtime for GGUF recognition in Subtitle Queue.
# Install alongside Vulkan. No changes to the system PATH or GPU driver.
[CmdletBinding()]
param(
    [string]$Support = (Join-Path $env:APPDATA 'com.cb\CB File Hub'),
    [string]$ArchiveDirectory
)
$ErrorActionPreference = 'Stop'
$version = 'b13718'
$archives = @{
    'llama-b13718-bin-win-cuda-13.5-x64.zip' = 'c82712c64e9c43b500985209d66b53414360cecfc157a5c15eabd0a692b8bc48'
    'cudart-llama-bin-win-cuda-13.5-x64.zip' = 'c2bf4cc202bfbaaa7a0b75f5082457c3811326947bb216059b72839d844e9cba'
}
$root = Join-Path $Support 'speech-runtime'
$destination = Join-Path $root "$version-windows_x64-cuda13"
if (Test-Path -LiteralPath $destination) {
    throw "CUDA runtime directory already exists at $destination"
}
$stage = Join-Path $root ('install-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $stage -Force
try {
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    foreach ($name in $archives.Keys) {
        if ($ArchiveDirectory) {
            $file = Join-Path $ArchiveDirectory $name
        } else {
            $file = Join-Path $stage $name
            Invoke-WebRequest -UseBasicParsing -Uri "https://github.com/ggml-org/llama.cpp/releases/download/$version/$name" -OutFile $file
        }
        if ((Get-FileHash -Algorithm SHA256 -LiteralPath $file).Hash -ne $archives[$name]) {
            throw "Invalid checksum for $name"
        }
        $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $file).Path)
        try {
            foreach ($entry in $zip.Entries) {
                if ($entry.Name -match '^(llama-server\.exe|LICENSE[\w.-]*|[\w.-]+\.dll)$' -and
                    ($entry.Name -notlike '*-impl.dll' -or $entry.Name -eq 'llama-server-impl.dll')) {
                    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $stage $entry.Name))
                }
            }
        } finally {
            $zip.Dispose()
        }
        if (!$ArchiveDirectory) { Remove-Item -LiteralPath $file }
    }
    $devices = & (Join-Path $stage 'llama-server.exe') --list-devices 2>&1
    if ($LASTEXITCODE -ne 0 -or !($devices -match 'CUDA0:')) {
        throw 'No compatible CUDA device detected'
    }
    [IO.Directory]::Move((Resolve-Path -LiteralPath $stage).Path, $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($destination))
    Write-Output "Installed queue CUDA runtime at $destination"
} finally {
    if (Test-Path -LiteralPath $stage) {
        $resolvedStage = (Resolve-Path -LiteralPath $stage).Path
        if ([IO.Path]::GetDirectoryName($resolvedStage) -eq (Resolve-Path -LiteralPath $root).Path -and
            [IO.Path]::GetFileName($resolvedStage) -match '^install-[0-9a-f]{32}$') {
            Remove-Item -Recurse -Force -LiteralPath $resolvedStage
        }
    }
}
