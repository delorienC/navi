# Navi

**Ein Experiment, auf privaten Testfahrten ausprobiert, nicht systematisch erprobt.** Navi ist eine selbstgebaute Navigations-App zum Ausprobieren, kein Produkt.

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

- **Nicht systematisch erprobt.** Getestet wurde auf dem Rechner, im Emulator und auf einigen privaten Testfahrten mit einem Android-Handy. Manche Funktionen sind noch nie im Auto gelaufen. Auf dem iPhone lief Navi noch nie.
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
3. **Prüfen lassen:** Dafür gibt es NellySoft (privat; öffentlich mit derselben Funktion: [Northrepo](https://github.com/delorienC/northrepo)), mein zweites Claude-Projekt, ein Team aus KI-Agenten mit festen Rollen (Software, Recht, Gestaltung). Am 21.12.2026 haben die KI-Agenten Adam (Code), Mara (Sicherheit), Kassandra (Risiken), Konstantin (Recht und Datenschutz), Themis (Strafrecht) und Torsten (Gegenprobe) Navi geprüft. KI-Agenten sind Prüfhilfen, keine Rechtsberatung und keine unabhängige Prüfung: Sie laufen mit demselben Claude.
4. **Verbessern:** Die wichtigsten Funde sind behoben, jeder mit einem Test.

Danach kam eine Woche Ausbau, siehe „Wie die Woche lief“. Was schon geht, was fehlt und was ich gelernt habe, steht in [REVIEW.md](REVIEW.md).

**Mein Zwischenstand:** Vom Satz zur laufenden App ist es heute nicht mehr weit. Von der laufenden App zu einer, auf die man sich verlässt, braucht es noch jemanden, der weiß, was er will, nachprüft und entscheidet.

## Wie die Woche lief

Vom 21. bis 26.12. habe ich Navi weiter ausgebaut, teils am Rechner, teils von unterwegs mit dem Smartphone. Für jede Rückmeldung bin ich rechts rangefahren und habe sie gesprochen oder getippt. Neue Versionen kamen unterwegs über den Chat aufs Handy; dafür musste das App-Paket unter 30 MB bleiben. Nach Testfahrten haben Claude und ich zu Hause die Testprotokolle ausgewertet, Fehler behoben und mit Tests abgesichert. Gearbeitet habe ich diesmal lokal und ohne Issues; alles kam danach in einem PR hierher. Anschließend habe ich den Code benoten lassen: Noten, Funde und Issues stehen im [Selbsttest](docs/SELBSTTEST.md). Eine Fallstudie folgt.

## Funktionen

**Karte und Suche**
- Karte mit eigenem Standort, Zoomen, Drehen und Legende; bewusst blass gehalten, damit Route und Meldungen herausstechen
- Nachtkarte, die sich nach Sonnenuntergang von selbst einschaltet
- Suche nach Adressen, Orten und Geschäften mit Vorschlägen beim Tippen, zuletzt gesuchte Ziele (löschbar), Favoriten „Zuhause“ und „Arbeit“
- Ziel per langem Drücken auf die Karte setzen

**Routen**
- für Auto, Motorrad, Fahrrad und zu Fuß, mit Dauer, Strecke und Ankunftszeit
- zur Wahl: Schnellste, Kürzeste, Bequemste (wenig Ampeln und Abbiegen), Sparsamste
- Schönste Route und Ausflug: vorbei an Aussichtspunkten, Burgen, Altstädten, Wald und Wasser, mit Namen der Sehenswürdigkeiten

**Unterwegs**
- Abbiegehinweise und deutsche Ansagen; je schneller man fährt, desto früher
- neue Route, wenn du abweichst; ohne Netz sucht Navi auf dem Handy
- Tempolimit aus den OpenStreetMap-Daten, getrennt von deinem eigenen Tempo, und auf Wunsch, was zu schnelles Fahren kosten würde
- Meldungen zu Stau, Baustellen und Sperrungen auf Autobahnen (Autobahn GmbH des Bundes), mit Umleitung
- freie Fahrt ohne Ziel, mit Limits und Hinweisen
- Vorsicht-Hinweise vor Stellen mit vielen Unfällen und wenn das Limit voraus um 40 km/h oder mehr sinkt und du zu schnell bist, abschaltbar. Selten: höchstens alle drei Minuten einer je Art. Die Unfallstellen kommen aus dem amtlichen Unfallatlas, nie von Blitzern
- Parkplatzsuche: Wege zu Parkplätzen in der Nähe, auch ohne Ziel. Ob ein Platz frei ist, weiß Navi nicht
- Head-up-Anzeige: zeigt Pfeil, Entfernung und Tempo gespiegelt für die Windschutzscheibe
- Warnung „Kein GPS“, wenn keine Position mehr kommt
- Simulationsmodus, um eine Route ohne Fahren auszuprobieren

**Sprache und eigene Schilder**
- Tempolimits, Baustellen und Schilder per Sprache merken, zum Beispiel „Tempolimit 50“; eigene Angaben gehen vor denen der Karte und bleiben auf dem Handy
- „Gemerkte Schilder zurücksetzen“ löscht gemerkte Tempolimits, Schilder, Ortsgrenzen, Baustellen, Fragen zur Fahrt mit ihren Fotos und ergänzte Zusätze; alles außer den Fragen, Fotos und Zusätzen wird vorher auf dem Handy gesichert und lässt sich zurückholen; bis dahin bleibt die Sicherung liegen
- Mikrofon über Bluetooth (Android ab Version 12, ab Werk aus): Mit „Über Bluetooth hören“ hört Navi über ein verbundenes Headset oder die Freisprechanlage. Solange es darüber hört, klingen Musik und Ansagen dort wie beim Telefonieren; im Auto kann „Anruf“ stehen und die Musik verstummen
- Testmodus: schreibt mit, was Navi hört, versteht und tut, damit sich eine Fahrt danach auswerten lässt. Aus, bis man ihn einschaltet
- Akkuverbrauch je Fahrt, auch getrennt nach Ansicht, Mikrofon und Schilder-Kamera. Gemessen wird das ganze Handy, nicht Navi allein; am Ladekabel wird nicht gemessen. Nur Android
- Schilder-Kamera (ein Versuch, ab Werk aus, nur Android): Die Kamera erkennt Schilder, trägt sie selbst ein und ändert damit auch dein Limit. Sie kann sich irren. Zusatzschilder wie „2 km“, „22–6 Uhr“ oder „bei Nässe“ liest sie nur zum Teil: Auf Fotos, die sie nie gesehen hatte, las sie 5 von 12 richtig, 7 gar nicht und keines falsch; Pfeile nach links oder rechts versteht sie noch nicht; bleibt ein Zusatz ungelesen, gilt das Schild wie ohne ihn. Sie kennt Tempolimits von 10 bis 130 und 25 weitere Schilder, zum Beispiel Vorfahrt, Stopp, Überholverbot, Baustelle, Kurven und das Ende aller Streckenverbote. Ortsschilder, Zone 30, Autobahnschilder, LED-Anzeigen und 5 km/h kennt sie nicht. Sie sucht nur in einem Bogen an den Bildrändern: rechts, oben und links. Die Straße in der Mitte bleibt frei, damit Aufkleber auf Lkw weniger stören. Eine gelesene Baustelle wächst auf der Karte mit deiner Fahrt, bis die Kamera das Ende aller Streckenverbote sieht oder die Länge vom Zusatzschild erreicht ist. Danach kennt Navi Länge und Limit und rechnet sie bei Routen aus dem Netz in die Fahrzeit ein; geraten wird nichts. Ist ein Eintrag falsch, nimmt ihn „Falsch“ 8 Sekunden lang zurück. Bei eingeschaltetem Mikrofon reicht es, „Nein“ oder „Falsch“ zu sagen. Danach geht es über „Schilder prüfen“. Dort bleibt jeder Eintrag 7 Tage mit Foto sichtbar, und „Ergänzen“ fügt hinzu, was noch unter dem Schild stand: ein zweites Schild, Uhrzeit, Länge, Beginn, Pfeil, „bei Nässe“ oder „nur Lkw“. Ist die Kamera unsicher, gilt ein Limit vielleicht nur für Abbieger oder nur bei Nässe, fragt sie und trägt es erst nach „Ja“ ein, getippt oder gesagt, das für Abbieger auch, wenn du die Ausfahrt nimmst. Ohne Antwort fragt sie nach der Fahrt noch einmal. Findet sie an einer gespeicherten Baustelle kein Schild mehr, löscht sie die Baustelle und fragt nach der Fahrt, ob sie wirklich weg ist. Ihr Zeichen oben rechts zeigt, ob sie gerade ein Schild liest, eines nicht lesen konnte oder schlecht sieht (zu dunkel, unscharf, zu langsam). Ein Tipp darauf öffnet im Stand das Ausrichten: Dort siehst du den Bogen und sie umrahmt gefundene Schilder. Der Bogen stellt sich selbst ein: die Höhe im Stand nach der Neigung des Handys, die Seite beim Anfahren und Bremsen auf gerader Strecke. Das ist berechnet und simuliert, auf der Straße noch nicht geprüft. Du kannst den weißen Strich auch selbst ans Ende der Straße ziehen, das gilt, solange das Handy so steht. Ein Tipp ins Bild, etwa auf ein Schild, stellt nur scharf. Warnschilder, zum Beispiel vor einer Engstelle oder Spurrillen, stehen danach links in der Liste: so lange, wie das Zusatzschild sagt, sonst 500 m und im Ort 200 m. Diese Strecke ist geschätzt, deshalb steht keine Zahl dabei. Andere Schilder bleiben, bis ihre Stelle vorbei ist: ein Kurvenschild bis hinter die Kurve, Vorfahrt und Stopp bis hinter die nächste Kreuzung, Ampel, Zebrastreifen und Bahnübergang bis dort, ein Überholverbot bis zum Ende-Schild oder bis du abbiegst. Ein Limit, das die Kamera gelesen hat, gilt bis zum nächsten Schild oder bis du die Straße wechselst, auch wenn in der Karte ein anderer Wert steht. Mit „Alle Schilder anzeigen“ zeigt Navi zum Testen auch bekannte und nicht eingetragene Schilder. Geprüft mit 300 fremden Straßenfotos: 126 von 129 Tempolimits und die meisten der anderen Schilder richtig, keins verwechselt; auf der Straße noch nicht

**Ohne Netz**
- Karte, Routen und die Suche nach Orten und Straßen, aber ohne Hausnummern

Die Funktionen ohne Netz, die Routen zur Wahl, die schönste Route und die Parkplatzsuche brauchen Straßendaten auf dem Handy. Diese Dateien liegen **nicht** in diesem Repo. Man baut sie mit den Skripten in `tool/` aus freien OpenStreetMap-Auszügen, siehe [assets/roads/README.md](assets/roads/README.md). Ohne sie fragt Navi die Dienste unten.

Alle Angaben ohne Gewähr. Tempolimits, Schilder und Parkregeln stammen aus OpenStreetMap oder von dir und können falsch, veraltet oder lückenhaft sein; es gelten immer die Verkehrsschilder. Verkehrsmeldungen können veraltet sein.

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

Aufbau, mit Diagrammen in [docs/AUFBAU.md](docs/AUFBAU.md):

- `lib/screens/` – die Karte und die Seite mit den Sprachbefehlen
- `lib/widgets/` – Anzeigen und Knöpfe
- `lib/logic/` – Abläufe: Navigation, freie Fahrt, Sprache, Tempolimits, Stau, Parken
- `lib/services/` – Dienste, Position und Navigationslogik; `navigation_engine.dart` hält die Position auf der Route
- `lib/services/offline/` – Routen und Suche auf dem Handy
- `lib/services/own_map/` – die selbst gezeichnete Karte
- `lib/texts*.dart` – alle Texte der Oberfläche
- `android/app/src/main/cpp/` – das Lesen der Schilder in C++, weil es in Dart auf dem Handy zu lange dauerte; für die Tests baut `tool/native_reader.dart` es mit `g++`
- `tool/` – Skripte (Python), die aus OpenStreetMap-Auszügen die Straßendaten bauen, und die Programme, mit denen die Schilder-Kamera das Lesen gelernt hat und gemessen wird
- `test/` – rund 1.940 Tests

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

Notizen an OpenStreetMap (api.openstreetmap.org) sind im Code vorbereitet, aber ausgeschaltet. Straßendaten lädt Navi nur, wenn beim Bauen eine eigene Adresse dafür angegeben wird; voreingestellt ist keine.

## Datenschutz

Navi hat keinen eigenen Server, kein Konto und keine Werbung. Favoriten und letzte Ziele
speichert die App auf dem Gerät. Beim Start einer Navigation speichert sie außerdem den Rückweg (er
enthält Start und Ziel) für Funklöcher; „Verlauf löschen“ entfernt die letzten Ziele und den Rückweg. Android-Sicherungen
in die Cloud sind ausgeschaltet; beim direkten Umzug auf ein neues Handy kann Android sie mitnehmen. Auf dem iPhone können die Daten in der iCloud- oder Geräte-Sicherung landen.

Auch geladene Kartenbilder und Straßendaten bleiben auf dem Handy, damit sie nicht jedes Mal neu geladen werden. An ihnen lässt sich ablesen, in welchen Gegenden du unterwegs warst. „Verlauf löschen“ entfernt sie nicht.

Damit Karte, Suche, Route, Tempolimits und Verkehrsmeldungen funktionieren, gehen Daten an die Dienste oben:

- **Karte:** welcher Kartenausschnitt zu sehen ist
- **Suche:** der Suchtext und dein ungefährer Standort (auf etwa 1 km gerundet)
- **Ziel per langem Drücken:** die genaue Stelle auf der Karte
- **Route:** Start und Ziel, genau
- **Tempolimits und Straßendaten (Overpass):** die Gegend um deine Position und entlang deiner geplanten Route
- **Spracheingabe:** Navi nutzt die Spracherkennung des Handys. Sie kann deine Stimme an den Anbieter dieser Erkennung schicken, zum Beispiel Google oder Apple. Navi selbst speichert keinen Ton. Das Mikrofon ist aus, bis du es antippst. Navi hört über das Handy. Ab Android 12 kannst du unter „Kartenansicht“ den Schalter „Über Bluetooth hören“ einschalten, dann hört es über ein verbundenes Headset oder die Freisprechanlage. Auf dem iPhone kann das System selbst ein solches Gerät als Mikrofon wählen. Es kann auch hören, was andere im Auto sagen: Sag ihnen vorher Bescheid.
- **Autobahn-Meldungen (verkehr.autobahn.de):** welche Autobahnen abgefragt werden; die Antwort enthält Meldungen, keine Daten über dich

**Schilder-Kamera:** Nur Android, ab Werk aus. Ist sie an, sucht Navi im Kamerabild nach Verkehrsschildern und trägt erkannte mit Ort auf dem Handy ein. Die Bilder werden nur auf dem Handy ausgewertet. Zu jedem eingetragenen oder gefragten Schild speichert Navi den kleinen Ausschnitt und ein ganzes Foto, nur auf dem Handy und nicht in Backups. Die Fahrbahn in der Mitte wird vor dem Speichern grob unscharf gemacht; am Rand können Menschen, Häuser und Kennzeichen zu sehen sein. Beides bleibt 7 Tage, auch nach deiner Antwort (war Navi so lange zu, wird es beim nächsten Start gelöscht). „Löschen“ am Eintrag löscht es sofort. Gesendet wird nichts.

**Fotos für das Training:** Ab Werk aus, nur ab Android 11. Schaltest du „Fotos für das Training bereitstellen“ ein, legt Navi die Fotos geprüfter Schilder mit dem Erkannten und deinen Antworten, ohne Ort und Uhrzeit, in einen Ordner, den ein Rechner auslesen kann, dem du das Debugging erlaubt hast, je nach Handy auch ein Rechner am USB-Kabel mit „Dateiübertragung“. Andere Apps kommen nicht heran. Gelöscht werden sie nach 7 Tagen (war Navi so lange zu, beim nächsten Start), mit dem Eintrag oder beim Ausschalten, auch wenn du die Schilder-Kamera ausschaltest.

Nur auf dem Handy bleiben deine gemerkten Schilder, Tempolimits, Baustellen und Strecken, die Sicherung vom Zurücksetzen, die Zusätze, die du bei Schildern ergänzt hast (mit Ort, ohne Frist, bis du zurücksetzt), dein Parkausweis-Gebiet, der Akkuverbrauch der letzten 20 Fahrten (mit Datum und Dauer, ohne Ort, löschbar) und das Testprotokoll; Navi verschickt sie nicht. Das Protokoll ist aus, bis du es einschaltest. Es enthält Zeiten, Standorte, Tempo, Fahrtrichtung, Akkustand, Routen, angezeigte Schilder, Gemerktes, was die Schilder-Kamera erkannt hat und wie hell und scharf ihre Bilder waren (keine Bilder), und alles, was die Spracherkennung verstanden hat, auch Worte von Mitfahrern, aber keinen Ton. Bis zu 20 Protokolle bleiben, bis du sie löschst. Ab Android 11 kann ein Rechner sie auslesen, dem du das Debugging erlaubt hast, je nach Handy auch ein Rechner am USB-Kabel mit „Dateiübertragung“; andere Apps kommen nicht heran. Bis Android 10 liegen sie im internen Speicher der App, den weder andere Apps noch so ein Rechner lesen können. Wer sie weitergibt, auch an eine KI zur Auswertung, gibt diese Angaben mit.

Jeder Dienst sieht dabei auch deine IP-Adresse. Die Datenschutzerklärungen der Betreiber stehen in der Tabelle oben.

## Wer hat das gemacht?

Idee und Projektleitung: [delorienC](https://github.com/delorienC), mit Anforderungen, Prioritäten, Testfahrten und dem Ablauf für Prüfung und Freigabe.
Code, Tests und Texte hat Claude geschrieben. Ob rein von KI geschriebener Code
urheberrechtlich geschützt ist, ist offen; die Lizenz unten gilt, soweit Schutz besteht.

## Lizenz

Navi steht unter der [PolyForm Noncommercial License 1.0.0](LICENSE.md). Kurz gesagt, maßgeblich ist der Lizenztext:

- **Erlaubt:** nutzen, ändern und weitergeben für nicht kommerzielle Zwecke. Dazu gehören privates Lernen, Hobby, Forschung und Test sowie die Nutzung durch gemeinnützige Organisationen, Bildungs- und Forschungseinrichtungen und Behörden.
- **Nicht erlaubt:** verkaufen oder für kommerzielle Zwecke nutzen, zum Beispiel im Geschäftsbetrieb eines Unternehmens oder für bezahlte Aufträge. Eine Erlaubnis dafür biete ich nicht an, Navi ist mein privates Experiment.
- **Beim Weitergeben:** Der Lizenztext oder sein Link und der Vermerk „Required Notice“ bleiben dabei. Bitte gib Navi nicht als dein eigenes Werk aus. Name „Navi“ und Bilder sind nicht mitlizenziert.

Required Notice: Copyright (c) 2026 delorienC (https://github.com/delorienC)

Die Kartendaten, auch die in `assets/roads/states.json` (Umrisse von Geofabrik) und `test/fixtures/`, stammen von OpenStreetMap (© OpenStreetMap-Mitwirkende, [ODbL 1.0](https://opendatacommons.org/licenses/odbl/1-0/)). Die Verkehrsmeldungen, auch die in `test/fixtures/`, stammen von der Autobahn GmbH des Bundes. Die Unfallstellen stammen aus dem [Unfallatlas](https://unfallatlas.statistikportal.de/) 2023 bis 2025, © Statistische Ämter des Bundes und der Länder, [Datenlizenz Deutschland Namensnennung 2.0](https://www.govdata.de/dl-de/by-2-0), Daten verändert (nur Stellen mit vielen Unfällen); die Datei liegt nicht in diesem Repository. Alle drei fallen nicht unter diese Lizenz.

Das Lesen der Schilder hat Navi aus den [German Traffic Sign Benchmarks](https://benchmark.ini.rub.de/) (Houben, Stallkamp, Salmen, Schlipsing, Igel; frei für jeden Zweck) und aus gezeichneten Schildern in der Schrift [DINish](https://github.com/playbeing/dinish) (SIL Open Font License) gelernt. Fotos und Schrift liegen nicht in diesem Repository. Die amtlichen Schilder in `test/fixtures/signs/` sind gemeinfrei.

Es gilt die gesetzliche Haftung.

---

Erarbeitet von [delorienC](https://github.com/delorienC) zusammen mit Claude, dem KI-Assistenten von Anthropic.
