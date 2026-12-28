param([switch]$ForPackagedApp)

$ErrorActionPreference = 'Stop'
$target = Join-Path $PSScriptRoot 'build'
if ($ForPackagedApp) {
    $target = Join-Path $env:LOCALAPPDATA 'NexusRemote\viiper'
}
New-Item -ItemType Directory -Force -Path $target | Out-Null
$base = 'https://github.com/Alia5/VIIPER/releases/download/v0.10.3'
$files = @{
    'viiper-windows-amd64.exe' = 'f5ef497871cfd6ceee7819964a6759a73eb7c7de2b4ce6ac471974d5b2b96f81'
    'viiper-typescript-client-library.tgz' = '09f23fbee5aa64fd303fb9684aab695fe50574a742577f135bfd92dd2423c853'
}
foreach ($name in $files.Keys) {
    $file = Join-Path $target $name
    if (!(Test-Path -LiteralPath $file)) {
        curl.exe -fsSL "$base/$name" -o $file
        if ($LASTEXITCODE) { throw "Download failed for $name" }
    }
    if ((Get-FileHash -LiteralPath $file).Hash -ne $files[$name]) {
        throw "Unexpected SHA256 for $name"
    }
}
tar.exe -xf (Join-Path $target 'viiper-typescript-client-library.tgz') -C $target
if ($LASTEXITCODE) { throw 'Client extraction failed' }
Write-Output 'VIIPER files verified. Driver installation and backend selection are separate.'
