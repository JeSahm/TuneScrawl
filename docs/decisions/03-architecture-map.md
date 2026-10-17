# TuneScrawl architecture map

A one-page view of [03-architecture.md](03-architecture.md).

```mermaid
flowchart LR
  subgraph machine["Windows dev machine"]
    subgraph tools["tools/ (git-ignored)"]
      sdk["Flutter 3.47.6 + Dart 3.13.5<br/>tools/flutter"]
      cache["Package cache<br/>tools/pub-cache"]
    end
    subgraph app["flutter_app/"]
      main["lib/main.dart<br/>entry point"]
    end
    subgraph chrome["Chrome at localhost:8080"]
      ui["UI: header, Your ideas list,<br/>staff, recording controls"]
      mic["Microphone audio"]
      pitch["Pitch detection"]
      save["Saves as it goes"]
      notes["Transcribed notation"]
    end
  end

  github[("GitHub<br/>flutter/flutter")]
  google[("Google gstatic.com<br/>rendering engine + font")]

  github -- "setup: clone SDK" --> sdk
  sdk -- "flutter run -d chrome" --> main
  cache --> main
  main --> ui
  ui -- "record" --> mic --> pitch --> save
  ui -- "stop" --> notes
  ui -- "open saved draft" --> save
  google -. "fetched while running" .-> chrome
```

Web is the only platform set up so far. Windows desktop and Android aren't set up.
