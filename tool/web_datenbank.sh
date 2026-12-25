#!/bin/sh
# Holt sqlite3.wasm und übersetzt den drift-Worker, passend zu pubspec.lock.
# Nach jeder Änderung von drift oder sqlite3 im Wurzelverzeichnis aufrufen:
#   sh tool/web_datenbank.sh
#
# Der fertige Worker im drift-Paket ist gegen eine ältere sqlite3-Fassung
# übersetzt und passt nicht zu unserer sqlite3.wasm, daher selbst übersetzen.
set -e
version=$(awk '/^  sqlite3:$/{f=1} f&&/version:/{gsub(/"/,"",$2);print $2;exit}' pubspec.lock)
paket=$(sed -n 's/.*"rootUri": "file:\/\/\(.*\/sqlite3-'"$version"'\)".*/\1/p' .dart_tool/package_config.json)
soll=$(sed -n "s/.*'sqlite3.wasm': '\([0-9a-f]*\)'.*/\1/p" "$paket/lib/src/hook/asset_hashes.dart")
curl -sSfL -o web/sqlite3.wasm \
  "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-$version/sqlite3.wasm"
echo "$soll  web/sqlite3.wasm" | sha256sum -c -
dart compile js -O4 --no-source-maps -o web/drift_worker.js tool/drift_worker.dart
rm -f web/drift_worker.js.deps
