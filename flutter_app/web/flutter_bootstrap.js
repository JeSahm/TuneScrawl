{{flutter_js}}
{{flutter_build_config}}

// TuneScrawl runs fully offline. Load the rendering engine from this app's own
// files, and point fallback fonts at a local folder so the engine never asks
// Google Fonts for a missing character. Every font the app uses is bundled.
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "canvaskit/",
    fontFallbackBaseUrl: "assets/fallback-fonts/",
  },
});
