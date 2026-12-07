$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
flutter pub get
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
if (!(Test-Path web/sqlite3.wasm) -or !(Test-Path web/sqflite_sw.js)) {
    dart run sqflite_common_ffi_web:setup
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
flutter run -d web-server --web-hostname localhost --web-port 8080
exit $LASTEXITCODE
