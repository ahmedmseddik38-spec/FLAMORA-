param(
    [string]$ApiUrl = "http://10.0.2.2:8000"
)

$ErrorActionPreference = "Stop"

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
    Write-Error "Flutter SDK is not installed or not in PATH. Install Flutter and Android SDK first."
    exit 1
}

flutter pub get
flutter analyze
flutter build apk --release --dart-define=FLAMORA_API_URL=$ApiUrl

Write-Host ""
Write-Host "APK built successfully at:" -ForegroundColor Green
Write-Host "  d:\Antigravity\flamora\mobile_app\build\app\outputs\flutter-apk\app-release.apk"
