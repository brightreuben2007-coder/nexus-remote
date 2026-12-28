$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $python = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
    & $python windows_icon.py
    if ($LASTEXITCODE) { throw 'Icon generation failed' }
    $options = @(
        '--onefile', '--windowed', '--name', 'NEXUS Remote',
        '--specpath', 'build', '--icon', "$PSScriptRoot\build\nexus.ico",
        '--add-data', "${PSScriptRoot}\build\nexus.ico:.",
        '--add-data', "${PSScriptRoot}\..\mobile\assets\fonts:fonts",
        'main.py'
    )
    & $python -m PyInstaller @options
    if ($LASTEXITCODE) { throw 'Windows build failed' }
} finally {
    Pop-Location
}
