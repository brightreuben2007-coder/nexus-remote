$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $python = Join-Path $PSScriptRoot '.venv\Scripts\python.exe'
    & $python windows_icon.py
    if ($LASTEXITCODE) { throw 'Icon generation failed' }
    $options = @(
        '--onefile', '--windowed', '--name', 'NEXUS Remote',
        '--collect-all', 'winrt', '--collect-submodules', 'comtypes',
        '--hidden-import', 'pystray._win32',
        '--collect-all', 'av', '--collect-all', 'dxcam',
        '--collect-submodules', 'mss.windows', '--collect-all', 'pylibsrtp',
        '--specpath', 'build', '--icon', "$PSScriptRoot\build\nexus.ico",
        '--add-data', "$PSScriptRoot\gamepad\viiper_bridge.cjs:gamepad",
        '--add-binary', "${PSScriptRoot}\.venv\Lib\site-packages\vgamepad\win\vigem\client\x64\ViGEmClient.dll:vgamepad/win/vigem/client/x64",
        '--add-data', "${PSScriptRoot}\build\nexus.ico:.",
        '--add-data', "${PSScriptRoot}\..\mobile\assets\fonts:fonts",
        'main.py'
    )
    & $python -m PyInstaller @options
    if ($LASTEXITCODE) { throw 'Windows build failed' }
    & $python -m PyInstaller --onefile --windowed --name 'NEXUS Setup' --specpath build --icon "$PSScriptRoot\build\nexus.ico" --add-data "$PSScriptRoot\dist\NEXUS Remote.exe:." installer.py
    if ($LASTEXITCODE) { throw 'Installer build failed' }
} finally {
    Pop-Location
}
