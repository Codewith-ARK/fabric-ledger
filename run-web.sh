#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")"
flutter pub get
if [ ! -f web/sqlite3.wasm ] || [ ! -f web/sqflite_sw.js ]; then
  dart run sqflite_common_ffi_web:setup
fi
flutter run -d web-server --web-hostname localhost --web-port 8080
