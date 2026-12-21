# Was das Experiment gezeigt hat

Stand: 21.12.2026. Die Frage war: Wie weit kommt man mit einem Satz an die KI, und was braucht es danach noch?

Den Code hat Claude geschrieben und zuerst auch bewertet, dieselbe KI. Am 21.12.2026 haben außerdem KI-Agenten aus NellySoft geprüft: Adam (Code), Mara (Sicherheit), Kassandra (Risiken), Konstantin (Recht und Datenschutz), Themis (Strafrecht) und Torsten (Gegenprobe). NellySoft ist mein zweites Claude-Projekt, ein Team aus KI-Agenten mit festen Rollen. Auch sie laufen mit Claude. Es ist also ein ehrlicher Blick, aber keine unabhängige Prüfung und keine Rechtsberatung. Geprüft wurde auf dem Rechner und im Emulator, noch nicht auf einer echten Fahrt.

## Was schon geht

- Karte, Suche, Routen für Auto, Rad und Fuß, deutsche Ansagen und Neuberechnung
- Navigationslogik, Geometrie und Dienste sind von der Oberfläche getrennt
- keine Schlüssel im Code, nur verschlüsselte Verbindungen, sparsame Berechtigungen
- eine Simulation, um Routen ohne Fahrt auszuprobieren
- Head-up-Anzeige mit „Kein GPS“-Warnung

## Behoben

Tabelle 1: Funde, die behoben sind. Jeder hat einen Test, soweit sich das testen lässt.

| Nr. | Fund | Lösung |
|---|---|---|
| 1 | Ein ungenauer GPS-Punkt konnte die Position auf die Gegenfahrbahn springen lassen und zu früh „Ziel erreicht“ melden. | Sprünge zählen erst nach drei passenden Positionen, die Fahrtrichtung wird beachtet. |
| 2 | Fuhr man dieselbe Straße zurück, merkte die App das nicht. | Das löst jetzt eine neue Route aus. |
| 3 | Fiel GPS aus, blieb die letzte Anweisung einfach stehen. | Nach zehn Sekunden erscheint „Kein GPS“. |
| 4 | Suchvorschläge gingen im Ersatzfall an Nominatim, das verbietet dessen Nutzungsregel. | Nominatim wird nur noch bei abgeschickter Suche gefragt. |
| 5 | Die Suche bekam den genauen Standort. | Er wird auf etwa 1 km gerundet. |
| 6 | Der Hinweis auf OpenStreetMap lag hinter der unteren Leiste. | Er bleibt sichtbar. |
| 7 | Auf dem letzten Abschnitt stand schon „Ziel erreicht“ auf dem Bildschirm. | Dort steht jetzt „Der Route folgen“. |
| 8 | Das README versprach „wie Google Maps“ und nannte das Projekt „quelloffen“. | Beides ist gestrichen; die Lizenz verbietet kommerzielle Nutzung, der Quelltext ist einsehbar. |
| 9 | Eine Entwurfsdatei (`wip/`), die Flutter-Vorlagentexte und ein echter Ortsname in einem Test. | Aufgeräumt; Version steht auf 0.1.0. |
| 10 | Android hätte Favoriten und Verlauf in die Google-Sicherung aufgenommen. | `allowBackup` ist aus. |

Neu dazu kam die Head-up-Anzeige. Die Zahl der Tests stieg von 16 auf 35.

## Was in diesem Umbau dazukam

Die Punkte stehen im README unter „Funktionen“ und sind im Code umgesetzt und getestet: Neuberechnung ohne Netz, Beenden nach der Ankunft, blasse Karte mit Legende, Tempolimit aus OpenStreetMap, Autobahn-Meldungen, Verlauf löschen.

## Bekannte Lücken, nicht behoben

Diese Punkte sind offen. Bitte nicht überlesen.

Tabelle 2: Offene Punkte.

| Nr. | Bereich | Lücke |
|---|---|---|
| 1 | Technik | Nach dem Wechsel von Auto auf Rad oder nach dem Schließen des Ziels kann eine späte Antwort die falsche Route oder das falsche Ziel zeigen. |
| 2 | Technik | Als Start kann eine alte, gespeicherte Position dienen, bis die erste echte kommt. |
| 3 | Technik | `map_screen.dart` ist mit über 1.000 Zeilen noch zu groß. |
| 4 | Fahren | Nicht auf einer echten Fahrt erprobt. Die Head-up-Spiegelung ist ungetestet im Auto. |
| 5 | Recht | Ob rein von KI geschriebener Code urheberrechtlich geschützt ist, ist offen; das Verkaufsverbot ist nur so stark wie der Schutz. Eine Markenprüfung des Namens „Navi“ gab es nicht. |
| 6 | Recht | Die Prüfung durch KI-Agenten ersetzt keine Rechtsberatung. Die Dienste (OpenStreetMap, Photon, FOSSGIS, Overpass, Autobahn-API) sind für gelegentliche Nutzung gedacht; bei vielen Nutzern wären eigene Server nötig. |
| 7 | Daten | Tempolimits und Verkehrsmeldungen können fehlen, falsch oder veraltet sein. Meldungen gibt es nur für Autobahnen. |
| 8 | Vergleich | Keine Satellitenansicht, kein Dunkelmodus, keine Zwischenstopps, kein Bus, keine Bahn, kein Spurassistent, keine Detailseiten zu Orten. |

Nicht alles davon soll kommen. Die Frage ist nicht, ob Navi so viel kann wie die großen Apps, sondern ob es das kann, was ich brauche.

## Was ich gelernt habe

- **Ein Satz reicht für eine App, die läuft.** Für eine, auf die man sich verlässt, reicht er nicht.
- **Grüne Tests beweisen wenig, wenn niemand nach dem Richtigen fragt.** Alle 16 Tests waren grün, und trotzdem konnte die App sich verfahren.
- **Hinsehen lohnt sich.** Zwei Fehler fielen erst auf den Bildern der Oberfläche auf, nicht in den Tests.
- **Der Mensch wird nicht überflüssig, seine Aufgabe ändert sich:** sagen, was man will, nachprüfen und entscheiden.
