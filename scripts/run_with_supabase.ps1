# Run or build Bismillah with cloud sync enabled.
# The Flutter app lives at the repository root (flattened from the old
# bismillah_constructions/ subfolder). Credentials live in
# secrets/dart_defines.json (gitignored).
param(
  [ValidateSet('run', 'build-apk')]
  [string]$Action = 'run',
  [string]$Device
)

$ErrorActionPreference = 'Stop'
# scripts/ sits at the repo root, so the app root is this script's parent dir.
$root = Split-Path $PSScriptRoot -Parent
$defines = Join-Path $root 'secrets\dart_defines.json'

if (-not (Test-Path $defines)) {
  Write-Error @"
Missing $defines
Copy secrets\dart_defines.example.json to secrets\dart_defines.json and fill in your Supabase URL + anon key.
"@
}

Set-Location $root

$common = @('--dart-define-from-file=secrets/dart_defines.json')

switch ($Action) {
  'run' {
    if ($Device) {
      flutter run @common -d $Device
    } else {
      flutter run @common
    }
  }
  'build-apk' {
    flutter build apk --release @common
    if ($LASTEXITCODE -ne 0) { throw "flutter build apk failed ($LASTEXITCODE)" }
    $apkDir = Join-Path $root 'build\app\outputs\flutter-apk'
    $defaultApk = Join-Path $apkDir 'app-release.apk'
    $targetApk = Join-Path $apkDir 'bismillah.apk'
    if (Test-Path $defaultApk) {
      Copy-Item $defaultApk $targetApk -Force
      Write-Host "Created APK: $targetApk" -ForegroundColor Green
    }
    $distDir = Join-Path $root 'dist'
    if (-not (Test-Path $distDir)) { New-Item -ItemType Directory -Path $distDir | Out-Null }
    Copy-Item $defaultApk (Join-Path $distDir 'bismillah.apk') -Force
    Write-Host "Copied APK to dist: $distDir\bismillah.apk" -ForegroundColor Green

    $installerOut = Join-Path $root 'installer\output'
    if (Test-Path $installerOut) {
      Copy-Item $defaultApk (Join-Path $installerOut 'bismillah.apk') -Force
    }
  }
}
