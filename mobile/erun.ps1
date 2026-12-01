param(
    [string]$EmulatorId = "Pixel_3a_API_35"
)
& (Join-Path (Split-Path $PSScriptRoot -Parent) "erun.ps1") -EmulatorId $EmulatorId
