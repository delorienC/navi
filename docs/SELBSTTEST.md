# Selbsttest: Wie gut ist der Code?

Stand: 27.12.2026, geprüft wurde Commit `5c8bdd9`.

**Das ist ein Selbsttest, keine unabhängige Prüfung.** Claude hat den Code geschrieben, und auch die Prüfer sind KI-Agenten, die mit Claude laufen. Ein fremder Entwickler könnte strenger urteilen.

**Ergebnis: Schulnote 3.** Der Code ist brauchbar und an vielen Stellen sorgfältig. Zwei schwere Fehler hatte vorher kein Test gefunden.

## Warum ein Selbsttest?

Navi ist in einer Woche schnell gewachsen, zwischen Testfahrten und ohne Issues. Danach wollte ich wissen, was der Code taugt, und zwar bevor jemand etwas daran verbessert. Darum gab es zuerst Noten. Erst danach wird repariert.

Den Anstoß gab NellySoft ([Northrepo](https://github.com/delorienC/northrepo)), mein zweites Claude-Projekt: ein Team aus KI-Agenten mit festen Rollen. Das Repo ist privat. Wer sich die Rollen und Regeln ansehen will, findet sie in Northrepo, der öffentlichen Fassung mit derselben Funktion.

## Wer geprüft hat

Tabelle 1: Prüfer

| Nr. | Agent | Aufgabe |
|---|---|---|
| 1 | Adam (Code), erster Durchgang | Aufbau und Logik |
| 2 | Adam (Code), zweiter Durchgang | Dienste, Oberfläche, Texte, Werkzeuge |
| 3 | Mara (Sicherheit) | Sicherheit und Datenschutz |
| 4 | Torsten (Gegenprobe) | erster Eindruck und Ehrlichkeit der Texte, aus Sicht eines Kritikers |

Adam hat die beiden schweren Fehler mit eigenen Tests nachgestellt. Die übrigen Funde stammen aus dem Lesen des Codes.

## Das Zeugnis

Schulnoten von 1 (sehr gut) bis 6 (ungenügend). Wo zwei Durchgänge benotet haben, steht die zusammengefasste Note vorn. Die Gesamtnote hat Claude daraus gebildet.

Tabelle 2: Noten am 27.12.2026

| Nr. | Fach | Note | Warum |
|---|---|---|---|
| 1 | Aufbau | 3 (3 und 2,5) | Oberfläche und Logik sind getrennt, aber eine zentrale Klasse hängt mit fast allem zusammen. |
| 2 | Lesbarkeit | 3 (2,5 und 3) | Gute Namen, aber nicht im üblichen Dart-Format und zum Teil deutsche Kommentare. |
| 3 | Fehlerfreiheit | 3 (3,5 und 2,5) | Zwei schwere Fehler. |
| 4 | Tests | 2 (2 und 2) | 1.872 Tests bestehen, die beiden schweren Fehler fand aber keiner. |
| 5 | Sicherheit | 2,5 | Keine Schlüssel im Code, keine schwere Lücke gefunden. |
| 6 | Datenschutz | 3 | Der gespeicherte Rückweg bleibt trotz „Verlauf löschen“. |
| 7 | Ehrlichkeit der Texte | 3 | Grenzen stehen offen da, einige Angaben sind ungenau. |
| 8 | Erster Eindruck des PR | 4 | 624 Dateien auf einmal, Testläufe auf GitHub nicht sichtbar. |
| | **Gesamt** | **3** | |

## Die Funde

Tabelle 3: Funde und ihre Issues. Ob etwas behoben ist, zeigt das Issue.

| Nr. | Schwere | Fund | Issue |
|---|---|---|---|
| 1 | hoch | Gespeicherte Baustellen können verloren gehen. | [#2](https://github.com/delorienC/navi/issues/2) |
| 2 | hoch | Eine späte Antwort kann zum alten Ziel zurückführen. | [#3](https://github.com/delorienC/navi/issues/3) |
| 3 | mittel | „Verlauf löschen“ lässt den gespeicherten Rückweg stehen. | [#4](https://github.com/delorienC/navi/issues/4) |
| 4 | mittel | Fehler werden still verschluckt. | [#5](https://github.com/delorienC/navi/issues/5) |
| 5 | mittel | Verkehrssymbole sind für Vorleseprogramme unsichtbar. | [#6](https://github.com/delorienC/navi/issues/6) |
| 6 | mittel | Texte der Oberfläche stehen verstreut im Code. | [#7](https://github.com/delorienC/navi/issues/7) |
| 7 | mittel | Format, Kommentare und tote Reste. | [#8](https://github.com/delorienC/navi/issues/8) |
| 8 | mittel | Tests laufen auf GitHub nicht von selbst. | [#9](https://github.com/delorienC/navi/issues/9) |
| 9 | mittel | Zwei große Klassen sind nicht wirklich aufgeteilt. **Bleibt vorerst offen.** | [#10](https://github.com/delorienC/navi/issues/10) |
| 10 | niedrig | Kleinere Funde, gesammelt. | [#11](https://github.com/delorienC/navi/issues/11) |
| 11 | mittel | Ungenaue Angaben in den Texten. | [#12](https://github.com/delorienC/navi/issues/12) |

Funde zur Sicherheit stehen erst dann hier, wenn sie behoben sind.

## So wird jeder Fund bearbeitet

**UML-Aktivitätsdiagramm**

```mermaid
flowchart TD
    A(["Fund aus dem Selbsttest"]) --> B["Issue: was ist falsch, wie stellt man es nach"]
    B --> C["Lösungsentwurf mit Modell<br/>als Kommentar, von Claude"]
    C --> D{"Angelo gibt frei?"}
    D -->|"zurück, weil …"| C
    D -->|ja| E["Test, der scheitert"]
    E --> F["Reparatur, Test besteht"]
    F --> G["Ergebnis ins Issue"]
    G --> H["neu benoten"]
    H --> I(["delorienC übernimmt den PR"])
```

Diesen Ablauf habe ich festgelegt, auch dass der KI-Agent Angelo (Beratung) die Entwürfe freigibt und nicht ich. Angelo hat die Entwürfe nicht geschrieben, läuft aber ebenfalls mit Claude. Ich habe also nicht jeden Entwurf selbst geprüft. Den PR übernehme ich selbst.

## Was der Selbsttest nicht zeigt

- Gefahren wurde dafür nicht. Er sagt nichts darüber, wie sich Navi im Auto verhält.
- Das iPhone wurde nicht getestet, die App ist dafür noch nie gebaut worden.
- Fehler, für die Claude blind ist, können auch den Prüfern entgangen sein.
