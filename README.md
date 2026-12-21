# Navi

**Ein Experiment, nicht im Straßenverkehr erprobt.** Navi ist eine selbstgebaute Navigations-App zum Ausprobieren, kein Produkt.

**„Computer, bau mir ein Navi.“**

Auf der Enterprise sagt man dem Computer, was man braucht, und bekommt es. Wie nah sind wir da dran? Brauchen wir überhaupt noch fertige Apps, wenn wir uns mit KI unsere eigenen bauen können?

Navi ist mein Experiment dazu. Am Anfang stand ein einziger Prompt: eine Navigations-App mit Karte, Suche und Routen. Danach habe ich nachgebessert. Heraus kam eine App mit Karte, Suche, Routen und deutscher Sprachansage.

Ich habe Navi für mich gebaut und nutze es nur privat. Der Quelltext ist einsehbar, damit andere das Experiment nachvollziehen können. Nicht kommerziell nutzbar, siehe Lizenz.

## Warum nicht einfach eine fertige App?

Fertige Navigations-Apps sind gut und meist kostenlos. Aber ich kann nichts hinzufügen. Hätte ich gern eine Anzeige, die sich nachts in der Windschutzscheibe spiegelt, müsste ich zu einer anderen App wechseln und dafür auf vieles verzichten. Fertige Apps gibt es nur im Ganzen.

Bei einer eigenen App ist das anders. Da sage ich: „Computer, spiegel mir die Anzeige für die Windschutzscheibe.“

| So zeigt es das Handy (Simulation) | So sieht die Anzeige in der Scheibe aus (Simulation) |
|---|---|
| ![Gespiegelte Anzeige auf dem Handy](docs/head-up-gespiegelt.png) | ![Abbiegepfeil, 300 m, Rechts abbiegen auf Hauptstraße, 50 km/h](docs/head-up.png) |

Beide Bilder sind Simulationen, keine Aufnahmen aus einem Auto. Navi kann viel weniger als die großen Apps. Aber es kann genau das werden, was ich brauche.

## Bitte vorher lesen

- **Nicht auf einer echten Fahrt erprobt.** Getestet wurde auf dem Rechner und im Emulator, nicht im Straßenverkehr.
- **Handy fest in einer Halterung.** Bedien Navi nicht während der Fahrt. Wähle das Ziel vor dem Losfahren.
- **Verlass dich nicht allein darauf.** Karten, Routen, Ansagen, Tempolimits und Verkehrsmeldungen können falsch, unvollständig oder veraltet sein. Verkehrszeichen, die tatsächliche Verkehrslage und die Straßenverkehrsordnung gehen immer vor.
- **Head-up-Spiegelung nur mit Vorsicht.** Sie kann die Sicht stören. Befestige das Handy fest und flach, schalte die Spiegelung bei Problemen aus und probiere sie nicht zuerst im fahrenden Auto. Ob sie im Straßenverkehr erlaubt ist, hängt vom Einzelfall ab und liegt in deiner Verantwortung.
- **Keine Rechtsberatung.** Nichts hier ersetzt eine Anwältin oder einen Anwalt.
- **Nur privat.** Navi ist für mich gebaut und nur für den privaten Gebrauch gedacht.
- **Keine APK zum Weitergeben.** Die App ist mit dem Debug-Schlüssel signiert. Gib sie nicht weiter.
- **Wer Navi kopiert (Fork):** Ändere in `lib/services/api_config.dart` den User-Agent, damit die Betreiber der Dienste dich von mir unterscheiden können. Gibst du die App an viele Leute, trag eigene Server ein.
- **Sperren der Dienste nicht umgehen.** Sperrt ein Betreiber eine Kennung oder eine Adresse, ist das seine Entscheidung. Umgehe sie nicht.
- **Unabhängig:** Navi ist ein privates Experiment, nicht mit Anthropic verbunden und kein Teil von NellySoft. Claude ist eine Marke von Anthropic. Navi hat keine Verbindung zu Google; Google Maps ist eine Marke von Google.

## Wie das Experiment lief

1. **Bauen:** Claude, eine KI von Anthropic, schrieb die App nach meinen Anforderungen.
2. **Nachsehen:** Ich ließ den Code bewerten. Vieles ging schon, einiges fehlte, und ein Fehler konnte zu früh „Ziel erreicht“ melden.
3. **Prüfen lassen:** Dafür gibt es NellySoft, mein zweites Claude-Projekt, ein Team aus KI-Agenten mit festen Rollen (Software, Recht, Gestaltung). Am 21.12.2026 haben die KI-Agenten Adam (Code), Mara (Sicherheit), Kassandra (Risiken), Konstantin (Recht und Datenschutz), Themis (Strafrecht) und Torsten (Gegenprobe) Navi geprüft. KI-Agenten sind Prüfhilfen, keine Rechtsberatung und keine unabhängige Prüfung: Sie laufen mit demselben Claude.
4. **Verbessern:** Die wichtigsten Funde sind behoben, jeder mit einem Test.

Was schon geht, was fehlt und was ich gelernt habe, steht in [REVIEW.md](REVIEW.md).

**Mein Zwischenstand:** Vom Satz zur laufenden App ist es heute nicht mehr weit. Von der laufenden App zu einer, auf die man sich verlässt, braucht es noch jemanden, der weiß, was er will, nachprüft und entscheidet.

## Funktionen

- Karte (OpenStreetMap, bewusst blass gehalten, damit Route und Meldungen herausstechen) mit eigenem Standort, Zoomen, Drehen, „Nach Norden“-Knopf und kleiner Legende
- Suche nach Adressen, Orten und Geschäften mit Vorschlägen beim Tippen
  (Ergebnisse in deiner Nähe zuerst), zuletzt gesuchte Ziele (löschbar)
- Ziel per langem Drücken auf die Karte setzen
- Favoriten „Zuhause“ und „Arbeit“
- Routen für Auto, Fahrrad und zu Fuß, mit Alternativrouten, Dauer, Strecke, Ankunftszeit
- Liste aller Fahranweisungen
- Navigationsmodus:
  - Karte folgt dir und dreht sich in Fahrtrichtung, Zoom passt sich der Geschwindigkeit an
  - grüner Hinweisbalken mit Abbiegesymbol, Entfernung und Anweisung („Dann …“-Vorschau)
  - deutsche Sprachansagen („In 300 Metern rechts abbiegen auf …“), stummschaltbar
  - automatische Neuberechnung, wenn du von der Route abweichst; ohne Netz bleibt die alte Route
  - Restzeit, Reststrecke, Ankunftszeit, Geschwindigkeit
  - Tempolimit aus den OpenStreetMap-Daten, getrennt von deinem eigenen Tempo
  - Meldungen zu Stau, Baustellen und Sperrungen auf Autobahnen (Autobahn GmbH des Bundes), mit Warnung, wenn eine Sperrung auf der Route liegt
  - Bildschirm bleibt an; Navigation läuft auch bei gesperrtem Bildschirm weiter; nach der Ankunft beendet sie sich nach einigen Minuten selbst
- Head-up-Anzeige: zeigt Pfeil, Entfernung und Tempo gespiegelt für die Windschutzscheibe
- Warnung „Kein GPS“, wenn keine Position mehr kommt
- Simulationsmodus (▶-Knopf neben „Starten“), um eine Route ohne Fahren auszuprobieren

Alle Angaben ohne Gewähr. Tempolimits stammen aus OpenStreetMap und können falsch, veraltet oder lückenhaft sein; es gelten immer die Verkehrsschilder. Verkehrsmeldungen können veraltet sein.

## Android

Eine fertige APK gibt es hier nicht, und die selbstgebaute ist nicht zum Weitergeben gedacht. So baust du sie für dich selbst:

```
flutter build apk
```

Die Datei liegt danach unter `build/app/outputs/flutter-apk/`. Sprachansagen nutzen die
Text-to-Speech-Stimme des Handys; Deutsch sollte installiert sein.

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

- `lib/screens/map_screen.dart` – Karte, Suche, Routen und Ablauf der Navigation
- `lib/widgets/navigation_panels.dart` – Anzeigen während der Navigation
- `lib/widgets/head_up_view.dart` – Head-up-Anzeige
- `lib/services/navigation_engine.dart` – Navigationslogik (Position auf Route, Ansagen, Abweichung)
- `lib/services/routing_service.dart` – Routenberechnung (OSRM)
- `lib/services/geocoding_service.dart` – Suche (Photon, Ersatz Nominatim)
- `lib/services/instructions.dart` – deutsche Fahranweisungen
- `lib/services/api_config.dart` – Adressen der genutzten Dienste und User-Agent

## Genutzte Dienste

Alle kostenlos, ohne Konto und ohne Schlüssel, aber nur für gelegentliche, nicht kommerzielle Nutzung gedacht. Wer die App vielen Leuten gibt, trägt in `lib/services/api_config.dart` eigene Server ein.

| Nr. | Zweck | Dienst | Betreiber |
|---|---|---|---|
| 1 | Karte | tile.openstreetmap.org | [OpenStreetMap Foundation](https://wiki.osmfoundation.org/wiki/Privacy_Policy) |
| 2 | Routen | routing.openstreetmap.de, Ersatz router.project-osrm.org | [FOSSGIS e. V.](https://www.fossgis.de/datenschutzerklaerung) bzw. Project OSRM |
| 3 | Suche | photon.komoot.io, Ersatz nominatim.openstreetmap.org (nur bei abgeschickter Suche) | [komoot](https://www.komoot.com/privacy) bzw. [OpenStreetMap Foundation](https://wiki.osmfoundation.org/wiki/Privacy_Policy) |
| 4 | Tempolimits | Overpass-API mit OpenStreetMap-Daten: overpass.private.coffee, bei Ausfall overpass.kumi.systems | Betreiber dieser Overpass-Server |
| 5 | Stau, Baustellen, Sperrungen | verkehr.autobahn.de (Autobahn-API) | [Autobahn GmbH des Bundes](https://www.autobahn.de/datenschutz) |

Die Lizenz der Autobahn-Daten hat die Autobahn GmbH des Bundes nicht ausdrücklich erklärt. Navi nutzt sie als privates Forschungsexperiment ohne Gewinnabsicht und nennt die Quelle.

Die Karte braucht Internet; Offline-Karten wären eine mögliche Erweiterung.

## Datenschutz

Navi hat keinen eigenen Server, kein Konto und keine Werbung. Favoriten und letzte Ziele
speichert die App auf dem Gerät; „Verlauf löschen“ entfernt die letzten Ziele. Android-Sicherungen
sind ausgeschaltet. Auf dem iPhone können die Daten in der iCloud- oder Geräte-Sicherung landen.

Damit Karte, Suche, Route, Tempolimits und Verkehrsmeldungen funktionieren, gehen Daten an die Dienste oben:

- **Karte:** welcher Kartenausschnitt zu sehen ist
- **Suche:** der Suchtext und dein ungefährer Standort (auf etwa 1 km gerundet)
- **Ziel per langem Drücken:** die genaue Stelle auf der Karte
- **Route:** Start und Ziel, genau
- **Tempolimits (Overpass):** der Ausschnitt um deine Position
- **Autobahn-Meldungen (verkehr.autobahn.de):** welche Autobahnen abgefragt werden; die Antwort enthält Meldungen, keine Daten über dich

Jeder Dienst sieht dabei auch deine IP-Adresse. Die Datenschutzerklärungen der Betreiber stehen in der Tabelle oben.

## Wer hat das gemacht?

Idee, Anforderungen und Entscheidungen stammen von [delorienC](https://github.com/delorienC).
Code, Tests und Texte hat Claude geschrieben. Ob rein von KI geschriebener Code
urheberrechtlich geschützt ist, ist offen; die Lizenz unten gilt, soweit Schutz besteht.

## Lizenz

Navi steht unter der [PolyForm Noncommercial License 1.0.0](LICENSE.md). Kurz gesagt, maßgeblich ist der Lizenztext:

- **Erlaubt:** nutzen, ändern und weitergeben für nicht kommerzielle Zwecke. Dazu gehören privates Lernen, Hobby, Forschung und Test sowie die Nutzung durch gemeinnützige Organisationen, Bildungs- und Forschungseinrichtungen und Behörden.
- **Nicht erlaubt:** verkaufen oder für kommerzielle Zwecke nutzen, zum Beispiel im Geschäftsbetrieb eines Unternehmens oder für bezahlte Aufträge. Das geht nur nach schriftlicher Erlaubnis.
- **Beim Weitergeben:** Der Lizenztext oder sein Link und der Vermerk „Required Notice“ bleiben dabei. Bitte gib Navi nicht als dein eigenes Werk aus. Name „Navi“ und Bilder sind nicht mitlizenziert.

Required Notice: Copyright (c) 2026 delorienC (https://github.com/delorienC)

Die Kartendaten stammen von OpenStreetMap (© OpenStreetMap-Mitwirkende, ODbL), die Verkehrsmeldungen von der Autobahn GmbH des Bundes. Beide fallen nicht unter diese Lizenz.

Es gilt die gesetzliche Haftung.

---

Erarbeitet von [delorienC](https://github.com/delorienC) zusammen mit Claude, dem KI-Assistenten von Anthropic.
