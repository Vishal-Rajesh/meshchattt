$ErrorActionPreference = 'Stop'
$taskProjectRoot = Split-Path -Parent $PSScriptRoot
Push-Location -LiteralPath $taskProjectRoot
try {
    & flutter analyze
    if ($LASTEXITCODE -ne 0) { throw 'Flutter analysis failed.' }
    & flutter test
    if ($LASTEXITCODE -ne 0) { throw 'Flutter tests failed.' }
    Set-Location -LiteralPath (Join-Path $taskProjectRoot 'android')
    # Evaluation refers to development signing and unverified physical radio
    # acceptance. All automated checks and normal release optimization run.
    $taskBuildArguments = @(
        ':app:testDebugUnitTest', ':app:lintRelease', ':app:assembleRelease',
        '-Pkotlin.incremental=false', '-PmeshchatOfflineEngine=true'
    )
    & .\gradlew.bat @taskBuildArguments
    if ($LASTEXITCODE -ne 0) { throw 'Evaluation APK build failed.' }
    $taskOutput = Join-Path $taskProjectRoot 'dist'
    New-Item -ItemType Directory -Path $taskOutput -Force | Out-Null
    $taskApk = Join-Path $taskOutput 'MeshChat-evaluation.apk'
    Copy-Item -LiteralPath (Join-Path $taskProjectRoot 'build/app/outputs/apk/release/app-release.apk') -Destination $taskApk -Force
    Get-FileHash -LiteralPath $taskApk -Algorithm SHA256
    '{0}  MeshChat-evaluation.apk' -f (Get-FileHash -LiteralPath $taskApk -Algorithm SHA256).Hash |
        Set-Content -LiteralPath (Join-Path $taskOutput 'APK_SHA256.txt') -Encoding UTF8
    Write-Output 'APK built with Flutter checks, native unit tests, Android lint, and release optimization. See VALIDATION.txt for physical/security acceptance limits.'
} finally {
    Pop-Location
}
