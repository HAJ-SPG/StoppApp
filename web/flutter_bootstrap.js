{{flutter_js}}
{{flutter_build_config}}

// Linux ohne Spracheinstellung meldet z. B. „en-US@posix“. Daran scheitert Flutter
// beim Start. Die App ist ohnehin immer deutsch.
try {
  Intl.getCanonicalLocales([navigator.language, ...navigator.languages]);
} catch (_) {
  Object.defineProperty(navigator, 'language', { value: 'de-AT' });
  Object.defineProperty(navigator, 'languages', { value: ['de-AT'] });
}

(async () => {
  // Erst eine wartende neue Fassung übernehmen (pwa.js), dann starten.
  await window.stoppappBereit;
  const config = {
    // Eine Fassung für alle Browser, damit offline sicher die richtige da ist.
    canvasKitVariant: 'full',
    canvasKitBaseUrl: 'canvaskit/',
    fontFallbackBaseUrl: 'schriften/',
    // Für die Styles von Flutter, siehe Content-Security-Policy in tool/pwa_bauen.dart.
    nonce: 'stoppapp',
  };
  _flutter.loader.load({
    config,
    // Mit eigenem onEntrypointLoaded bekommt die Engine die Konfiguration nur hier.
    onEntrypointLoaded: async (start) => {
      try {
        const app = await start.initializeEngine(config);
        await app.runApp();
      } catch (e) {
        window.stoppappPwa.gescheitert();
        throw e;
      }
      const huelle = document.getElementById('start');
      if (huelle) huelle.remove();
    },
  });
})();
