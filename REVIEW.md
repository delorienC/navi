# Was das Experiment gezeigt hat

Stand: 21.12.2026, ergänzt am 27.12.2026. Die Frage war: Wie weit kommt man mit einem Satz an die KI, und was braucht es danach noch?

Den Code hat Claude geschrieben. Geprüft wurde er danach in zwei Runden, die Funde unten stammen aus beiden:

1. **19.12.2026:** Claude hat seinen eigenen Code bewertet. Zwei KI-Agenten haben Recht und Datenschutz geprüft.
2. **21.12.2026:** KI-Agenten aus NellySoft ([Northrepo](https://github.com/delorienC/northrepo)) haben geprüft: Adam (Code), Mara (Sicherheit), Kassandra (Risiken), Konstantin (Recht und Datenschutz), Themis (Strafrecht) und Torsten (Gegenprobe).

NellySoft ([Northrepo](https://github.com/delorienC/northrepo)) ist mein zweites Claude-Projekt, ein Team aus KI-Agenten mit festen Rollen. Auch sie laufen mit Claude. Es ist also ein ehrlicher Blick, aber keine unabhängige Prüfung und keine Rechtsberatung. Geprüft wurde damals auf dem Rechner und im Emulator. Die Agenten haben den Stand vom 21.12. gesehen; was danach kam, wurde am 27.12. geprüft und benotet, siehe [Selbsttest](docs/SELBSTTEST.md).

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

## Was die Woche danach gebracht hat

Vom 21. bis 26.12.2026 wuchs Navi weiter; die Funktionen stehen im README. Neu war vor allem der Weg: fahren, das Testprotokoll zu Hause auslesen, den Fehler suchen, beheben und mit einem Test absichern. Aus 35 Tests wurden rund 1.870.

Tabelle 2: Funde von den Testfahrten, die behoben sind.

| Nr. | Fund | Lösung |
|---|---|---|
| 1 | Ohne Netz wollte Navi nach dem Abbiegen mehrmals zum Umkehren schicken. | Navi sucht auf dem Handy eine Route, die in Fahrtrichtung weitergeht. |
| 2 | Eine Staumeldung blieb stehen, obwohl vor Ort kein Stau war. | Meldungen werden während der Fahrt neu geholt und verschwinden, wenn der Stau weg ist. |
| 3 | Manche Pfeile passten nicht zum Text der Ansage. | Das Zeichen folgt jetzt immer dem Text. |
| 4 | Hinweise blieben auf der Karte stehen. | Reine Hinweise gehen nach acht Sekunden weg. |
| 5 | Im Querformat war der Knopf „Starten“ nicht erreichbar, obwohl die Tests grün waren. | Titel und Knöpfe stehen fest, nur die Mitte scrollt. |

## Bekannte Lücken, nicht behoben

Diese Punkte sind offen. Bitte nicht überlesen.

Tabelle 3: Offene Punkte.

| Nr. | Bereich | Lücke |
|---|---|---|
| 1 | Technik | Als Start kann eine alte, gespeicherte Position dienen, bis die erste echte kommt. |
| 2 | Technik | Die Straßendaten liegen nicht im Repo. Ohne sie fehlen die Funktionen ohne Netz, die schönste Route und die Parkplatzsuche. |
| 3 | Fahren | Nur einzelne private Testfahrten mit einem Handy, keine systematische Erprobung. Manche Funktionen, zum Beispiel die Parkplatzsuche ohne Ziel, sind noch nicht im Auto gelaufen. Die Head-up-Spiegelung ist ungetestet im Auto. |
| 4 | iPhone | Der Code ist vorbereitet, aber nie für das iPhone gebaut worden. |
| 5 | Recht | Ob rein von KI geschriebener Code urheberrechtlich geschützt ist, ist offen; das Verkaufsverbot ist nur so stark wie der Schutz. Eine Markenprüfung des Namens „Navi“ gab es nicht. |
| 6 | Recht | Die Prüfung durch KI-Agenten ersetzt keine Rechtsberatung. Die Dienste (OpenStreetMap, Photon, FOSSGIS, Overpass, Autobahn-API) sind für gelegentliche Nutzung gedacht; bei vielen Nutzern wären eigene Server nötig. |
| 7 | Daten | Tempolimits, Schilder, Parkregeln und Verkehrsmeldungen können fehlen, falsch oder veraltet sein. Meldungen gibt es nur für Autobahnen. |
| 8 | Vergleich | Keine Satellitenansicht, keine Zwischenstopps, kein Bus, keine Bahn, kein Spurassistent, keine Detailseiten zu Orten. |

Nicht alles davon soll kommen. Die Frage ist nicht, ob Navi so viel kann wie die großen Apps, sondern ob es das kann, was ich brauche.

## Was ich gelernt habe

- **Ein Satz reicht für eine App, die läuft.** Für eine, auf die man sich verlässt, reicht er nicht.
- **Grüne Tests beweisen wenig, wenn niemand nach dem Richtigen fragt.** Alle 16 Tests waren grün, und trotzdem konnte die App sich verfahren.
- **Fahren zeigt, was kein Test zeigt.** Ein Funkloch, eine Umleitung und die Ansicht im Querformat brachten Fehler ans Licht, die am Schreibtisch niemand gesucht hatte.
- **Hinsehen lohnt sich.** Zwei Fehler fielen erst auf den Bildern der Oberfläche auf, nicht in den Tests.
- **Der Mensch wird nicht überflüssig, seine Aufgabe ändert sich:** sagen, was man will, nachprüfen und entscheiden.
