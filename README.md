# Folio

Native macOS-App von donePM zum schnellen Betrachten und Bearbeiten von Markdown-Dateien (CommonMark + GFM, LaTeX, Mermaid). Anforderungen: [docs/prd-v0.md](docs/prd-v0.md).

## Voraussetzungen

- macOS 27 auf Apple Silicon (arm64)
- Command Line Tools mit dem macOS-26.5-SDK (`xcode-select --install`); Xcode ist nicht nötig. Ein anderes SDK über `SDKROOT=… make`.

## Bauen und starten

```sh
make          # baut build/Folio.app (release, arm64, ad hoc signiert)
make run      # baut die App neu und startet sie
make test     # führt die Tests aus (Swift Testing)
make clean    # löscht .build und build
```

`make` übergibt `--disable-sandbox` an `swift`; ohne: `make SWIFT_FLAGS=`.

## Aufbau

| Pfad | Inhalt |
|------|--------|
| `Sources/FolioCore` | Logik, testbar |
| `Sources/FolioApp` | SwiftUI-Hülle |
| `Tests/FolioTests` | Tests |
| `App/` | `Info.plist` und `*.lproj/Localizable.strings` für das Bundle |
| `scripts/` | `bundle.sh` (App-Bundle), `test.sh` (Tests) |
| `docs/` | PRDs und Mockups |
| `spikes/` | Prototypen aus Phase 0 |

## CI

`.github/workflows/ci.yml` läuft bei jedem Pull Request, bei jedem Push auf `main` und von Hand (`workflow_dispatch`). Der Job `test` führt `make test` und `make app` aus.

## Release

Releases entstehen nur aus `main`, und nur wenn die CI auf dem letzten Commit von `main` grün ist.

Dass ein PR erst nach grünem `test` gemergt werden kann, ist eine Repo-Einstellung. Einmalig von einer Person mit Admin-Rechten auszuführen:

```sh
gh api -X PUT repos/donePM/folio/branches/main/protection --input - <<'JSON'
{
  "required_status_checks": { "strict": true, "contexts": ["test"] },
  "enforce_admins": false,
  "required_pull_request_reviews": null,
  "restrictions": null
}
JSON
```

## Lizenz

MIT, siehe [LICENSE](LICENSE).
