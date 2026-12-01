param(
    [string]$EmulatorId = "Pixel_3a_API_35"
)

$SdkDir = Join-Path $env:LOCALAPPDATA "Android\Sdk"
$EmulatorExe = Join-Path $SdkDir "emulator\emulator.exe"
$AdbExe = Join-Path $SdkDir "platform-tools\adb.exe"
if (-not (Test-Path $AdbExe)) { $AdbExe = "adb" }

Write-Host "Checking for running Android emulator..."
$devicesOutput = & $AdbExe devices 2>$null
$hasEmulator = ($devicesOutput -join "`n") -match "emulator-\d+\s+device"

if (-not $hasEmulator) {
    Write-Host "Launching Android emulator: $EmulatorId ..."
    Start-Process $EmulatorExe -ArgumentList "-avd", $EmulatorId, "-dns-server", "8.8.8.8", "-no-snapshot-load"
    Write-Host "Waiting for emulator to come online..."
    & $AdbExe wait-for-device
    while ($true) {
        $booted = (& $AdbExe shell getprop sys.boot_completed 2>$null | Out-String).Trim()
        if ($booted -eq "1") { break }
        Start-Sleep -Seconds 2
    }
    Write-Host "Emulator is ready!"
} else {
    Write-Host "Android emulator already running."
}

$MobileDir = Join-Path $PSScriptRoot "mobile"
Push-Location $MobileDir
try {
    Write-Host "Starting Verityra Bible Flutter app..."
    flutter run
} finally {
    Pop-Location
}
