# Navi – private Navigations-App

Navigations-App für Android und iPhone (Flutter), nur für den privaten Gebrauch.
Sie nutzt ausschließlich freie OpenStreetMap-Dienste, braucht also keinen API-Schlüssel
und verursacht keine Kosten.

## Funktionen (Version 1)

- Karte (OpenStreetMap) mit eigenem Standort, Zoomen, Drehen, „Nach Norden“-Knopf
- Suche nach Adressen, Orten und Geschäften mit Vorschlägen beim Tippen
  (Ergebnisse in deiner Nähe zuerst), zuletzt gesuchte Ziele
- Ziel per langem Drücken auf die Karte setzen
- Favoriten „Zuhause“ und „Arbeit“
- Routen für Auto, Fahrrad und zu Fuß, mit Alternativrouten, Dauer, Strecke, Ankunftszeit
- Liste aller Fahranweisungen
- Navigationsmodus wie bei Google Maps:
  - Karte folgt dir und dreht sich in Fahrtrichtung, Zoom passt sich der Geschwindigkeit an
  - grüner Hinweisbalken mit Abbiegesymbol, Entfernung und Anweisung („Dann …“-Vorschau)
  - deutsche Sprachansagen („In 300 Metern rechts abbiegen auf …“), stummschaltbar
  - automatische Neuberechnung, wenn du von der Route abweichst
  - Restzeit, Reststrecke, Ankunftszeit, Geschwindigkeit
  - Bildschirm bleibt an; Navigation läuft auch bei gesperrtem Bildschirm weiter
- Simulationsmodus (▶-Knopf neben „Starten“), um eine Route ohne Fahren auszuprobieren

## Android installieren

1. `navi.apk` aufs Handy laden (z. B. über Google Drive oder per USB).
2. Datei antippen. Android fragt einmal, ob Installationen aus dieser Quelle erlaubt sind: erlauben.
3. App „Navi“ öffnen und den Standortzugriff erlauben („Bei Nutzung der App“).
   Für Ansagen bei gesperrtem Bildschirm auch Benachrichtigungen erlauben.

Sprachansagen nutzen die Text-to-Speech-Stimme des Handys (Einstellungen → Sprache →
Sprachausgabe; Deutsch sollte installiert sein).

## iPhone

Der Code ist für iOS vorbereitet (Standort- und Hintergrund-Rechte sind eingetragen).
Zum Installieren braucht man einen Mac mit Xcode:

```
flutter build ios --release
open ios/Runner.xcworkspace   # in Xcode: Team (eigene Apple-ID) wählen, iPhone anschließen, ▶
```

Mit einer kostenlosen Apple-ID läuft die App 7 Tage und muss dann neu aufgespielt werden;
mit einem Apple-Developer-Konto (99 €/Jahr) ein Jahr bzw. über TestFlight.

## Entwickeln

```
flutter pub get
flutter test          # Logik-Tests (Geometrie, Anweisungen, Navigation)
flutter run           # auf angeschlossenem Gerät
flutter build apk     # Android-APK
```

Aufbau:

- `lib/screens/map_screen.dart` – gesamte Oberfläche (Karte, Suche, Routen, Navigation)
- `lib/services/navigation_engine.dart` – Navigationslogik (Position auf Route, Ansagen, Abweichung)
- `lib/services/routing_service.dart` – Routenberechnung (OSRM)
- `lib/services/geocoding_service.dart` – Suche (Photon, Ersatz Nominatim)
- `lib/services/instructions.dart` – deutsche Fahranweisungen
- `lib/services/api_config.dart` – Adressen der genutzten Dienste

## Genutzte Dienste

Alle kostenlos und für privaten Gebrauch mit wenigen Anfragen erlaubt:

| Zweck | Dienst |
|---|---|
| Karte | tile.openstreetmap.org |
| Routen | routing.openstreetmap.de (FOSSGIS), Ersatz router.project-osrm.org |
| Suche | photon.komoot.io, Ersatz nominatim.openstreetmap.org |

Die Karte braucht Internet; Offline-Karten wären eine mögliche Erweiterung.

## Entstehung

Navi ist ein Claude-Projekt. Die Idee, die Anforderungen und alle Entscheidungen
stammen von [delorienC](https://github.com/delorienC): eine Navigations-App wie
Google Maps, Android zuerst, kostenlos für alle, aber nicht verkäuflich. Den Code,
die Tests und diese Anleitung hat Claude (KI-Assistent von Anthropic) im Gespräch
mit ihm geschrieben. Den Anfang machte ein einziger Prompt, danach wurde die App
Schritt für Schritt besprochen und weiterentwickelt.

Wer die App weiterentwickeln möchte, kann das genauso machen: Repo klonen, Claude
oder einen anderen Assistenten dazunehmen und loslegen.

## Haftungsausschluss

Navi ist ein privates, nicht-kommerzielles und quelloffenes Hobbyprojekt. Die Software
wird ohne jede Gewähr bereitgestellt, so wie sie ist. Es gibt keine Garantie dafür,
dass Karten, Routen, Ansagen oder Ankunftszeiten richtig, vollständig oder aktuell sind.

Navi ist nicht dafür gedacht, sich im Straßenverkehr allein darauf zu verlassen.
Verkehrszeichen, die tatsächliche Verkehrslage und die Straßenverkehrsordnung gehen
immer vor. Bitte die App während der Fahrt nicht bedienen. Die Nutzung erfolgt auf
eigene Verantwortung.

## Lizenz

Der Code steht unter der [PolyForm Noncommercial License 1.0.0](LICENSE.md).
Jeder darf die App kostenlos nutzen, weitergeben und verändern, aber nur für
nicht-kommerzielle Zwecke. Verkaufen oder kommerziell einsetzen ist nicht erlaubt.

Required Notice: Copyright (c) 2026 delorienC (https://github.com/delorienC)

Die Kartendaten stammen von OpenStreetMap (© OpenStreetMap-Mitwirkende, ODbL) und
fallen nicht unter diese Lizenz.
