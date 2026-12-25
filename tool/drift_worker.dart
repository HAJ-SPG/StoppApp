import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:drift/wasm.dart';
import 'package:web/web.dart' as web;

/// Datenbank-Worker für den Browser, übersetzt nach web/drift_worker.js
/// (siehe tool/web_datenbank.sh).
void main() {
  if (globalContext.instanceOfString('SharedWorkerGlobalScope')) _anmelden();
  WasmDatabase.workerMainForOpen();
}

/// Hält ab der ersten Datenbank eine Web-Sperre mit der eigenen Adresse, solange
/// der Worker lebt. Daran erkennt die App einen, der nur hängt: Ein zweiter
/// daneben würde dessen Daten überschreiben (lib/plattform/umgebung_web.dart).
void _anmelden() {
  final ich = globalContext as web.SharedWorkerGlobalScope;
  final locks = (ich.navigator as JSObject).getProperty<web.LockManager?>('locks'.toJS);
  if (locks == null) return;
  var angemeldet = false;
  ich.addEventListener(
      'connect',
      ((web.MessageEvent e) {
        e.ports.toDart.first.addEventListener(
            'message',
            ((web.MessageEvent m) {
              final daten = m.data;
              if (angemeldet || !daten.isA<JSObject>()) return;
              if ((daten as JSObject).getProperty<JSAny?>('type'.toJS).dartify() != 'ServeDriftDatabase') return;
              angemeldet = true;
              JSPromise<JSAny?> halten(web.Lock? _) => Completer<JSAny?>().future.toJS;
              locks.request('stoppapp-worker:${ich.location.href}', halten.toJS);
            }).toJS);
      }).toJS);
}
