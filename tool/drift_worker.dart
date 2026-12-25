import 'package:drift/wasm.dart';

/// Datenbank-Worker für den Browser, übersetzt nach web/drift_worker.js
/// (siehe tool/web_datenbank.sh).
void main() => WasmDatabase.workerMainForOpen();
