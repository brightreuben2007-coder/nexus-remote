$ErrorActionPreference = 'Stop'
$folder = Join-Path $env:LOCALAPPDATA 'NexusSigning'
$env:NEXUS_KEYSTORE = Join-Path $folder 'release.p12'
$secret = Join-Path $folder 'password.dpapi'
$keytool = 'C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe'
if ($env:JAVA_HOME) {
    $keytool = Join-Path $env:JAVA_HOME 'bin\keytool.exe'
}
Push-Location $PSScriptRoot
try {
    if (!(Test-Path $env:NEXUS_KEYSTORE) -and !(Test-Path $secret)) {
        New-Item -ItemType Directory -Path $folder -Force | Out-Null
        $bytes = New-Object byte[] 32
        $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
        $rng.GetBytes($bytes)
        $rng.Dispose()
        ConvertTo-SecureString ([Convert]::ToBase64String($bytes)) -AsPlainText -Force |
            ConvertFrom-SecureString | Set-Content $secret
        $create = $true
    }
    $secure = Get-Content $secret | ConvertTo-SecureString
    $env:NEXUS_KEY_PASSWORD = [Net.NetworkCredential]::new('', $secure).Password
    if ($create) {
        & $keytool -genkeypair -alias nexus -keystore $env:NEXUS_KEYSTORE -storetype PKCS12 -storepass:env NEXUS_KEY_PASSWORD -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=NEXUS Remote'
        if ($LASTEXITCODE) { throw 'Signing key generation failed' }
    }
    if (!(Test-Path $env:NEXUS_KEYSTORE)) { throw 'Restore the existing release keystore before building.' }
    flutter --no-version-check build apk --release --no-pub
    if ($LASTEXITCODE) { throw 'Release build failed' }
} finally {
    Remove-Item Env:NEXUS_KEY_PASSWORD -ErrorAction SilentlyContinue
    Remove-Item Env:NEXUS_KEYSTORE -ErrorAction SilentlyContinue
    Pop-Location
}
