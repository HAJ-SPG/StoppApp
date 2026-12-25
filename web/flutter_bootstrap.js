{{flutter_js}}
{{flutter_build_config}}

(async () => {
  // Erst eine wartende neue Fassung übernehmen (pwa.js), dann starten.
  await window.stoppappBereit;
  _flutter.loader.load({
    config: {
      // Eine Fassung für alle Browser, damit offline sicher die richtige da ist.
      canvasKitVariant: 'full',
      canvasKitBaseUrl: 'canvaskit/',
      fontFallbackBaseUrl: 'schriften/',
    },
    onEntrypointLoaded: async (start) => {
      const app = await start.initializeEngine();
      await app.runApp();
      const huelle = document.getElementById('start');
      if (huelle) huelle.remove();
    },
  });
})();
