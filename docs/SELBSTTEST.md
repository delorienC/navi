# Selbsttest: Wie gut ist der Code?

Stand: 27.12.2026. Benotet wurde zweimal: vor den Reparaturen (Commit `5c8bdd9`) und danach (Commit `167e09d`).

**Das ist ein Selbsttest, keine unabhängige Prüfung.** Claude hat den Code geschrieben, und auch die Prüfer sind KI-Agenten, die mit Claude laufen. Ein fremder Entwickler könnte strenger urteilen.

**Ergebnis: Schulnote 3 vor den Reparaturen, 2,5 danach.** Der Code ist brauchbar und an vielen Stellen sorgfältig. Zwei schwere Fehler hatte vorher kein Test gefunden; sie sind behoben.

## Warum ein Selbsttest?

Navi ist in einer Woche schnell gewachsen, zwischen Testfahrten und ohne Issues. Danach wollte ich wissen, was der Code taugt, und zwar bevor jemand etwas daran verbessert. Darum gab es zuerst Noten. Erst danach wurde repariert und noch einmal benotet.

Den Anstoß gab NellySoft ([Northrepo](https://github.com/delorienC/northrepo)), mein zweites Claude-Projekt: ein Team aus KI-Agenten mit festen Rollen. Das Repo ist privat. Wer sich die Rollen und Regeln ansehen will, findet sie in Northrepo, der öffentlichen Fassung mit derselben Funktion.

## Wer geprüft hat

Tabelle 1: Prüfer

| Nr. | Agent | Aufgabe |
|---|---|---|
| 1 | Adam (Code), erster Durchgang | Aufbau und Logik |
| 2 | Adam (Code), zweiter Durchgang | Dienste, Oberfläche, Texte, Werkzeuge |
| 3 | Mara (Sicherheit) | Sicherheit und Datenschutz |
| 4 | Torsten (Gegenprobe) | erster Eindruck und Ehrlichkeit der Texte, aus Sicht eines Kritikers |

Adam hat die beiden schweren Fehler mit eigenen Tests nachgestellt. Die übrigen Funde der ersten Runde stammen aus dem Lesen des Codes. Benotet haben in beiden Runden dieselben Agenten.

## Das Zeugnis

Schulnoten von 1 (sehr gut) bis 6 (ungenügend). Wo zwei Durchgänge benotet haben, steht die zusammengefasste Note vorn. Die Gesamtnote hat Claude daraus gebildet.

Tabelle 2: Noten am 27.12.2026

| Nr. | Fach | Vorher | Nachher | Was sich geändert hat |
|---|---|---|---|---|
| 1 | Aufbau | 3 (3 und 2,5) | 3 (3 und 2,5) | Nichts Wesentliches. Eine zentrale Klasse hängt weiter mit fast allem zusammen, siehe [#10](https://github.com/delorienC/navi/issues/10). |
| 2 | Lesbarkeit | 3 (2,5 und 3) | 2 (2 und 2) | Übliches Dart-Format, englische Kommentare, keine Datei der App über 400 Zeilen. |
| 3 | Fehlerfreiheit | 3 (3,5 und 2,5) | 2,5 (2,5 und 2) | Die beiden schweren Fehler sind behoben. Die zweite Runde fand neue, kleinere. |
| 4 | Tests | 2 (2 und 2) | 2 (1,5 und 2,5) | Mehr Tests. Abzug, weil der erste Lauf auf GitHub noch scheiterte. |
| 5 | Sicherheit | 2,5 | 2,5 | Eine Lücke bei alten Android-Versionen ist geschlossen. |
| 6 | Datenschutz | 3 | 2,5 | „Verlauf löschen“ entfernt jetzt auch den Rückweg. |
| 7 | Ehrlichkeit der Texte | 3 | 2,5 | Angaben berichtigt und ergänzt. |
| 8 | Erster Eindruck des PR | 4 | 3 | Issues, Entwürfe und Testläufe sind sichtbar. Der PR bleibt sehr groß. |
| | **Gesamt** | **3** | **2,5** | |

Was die zweite Runde gefunden hat, wurde danach behoben (Tabelle 4). Dafür gab es keine dritte Benotung.

## Die Funde

Tabelle 3: Funde der ersten Runde

| Nr. | Schwere | Fund | Issue | Stand |
|---|---|---|---|---|
| 1 | hoch | Gespeicherte Baustellen konnten verloren gehen. | [#2](https://github.com/delorienC/navi/issues/2) | behoben |
| 2 | hoch | Eine späte Antwort konnte zum alten Ziel zurückführen. | [#3](https://github.com/delorienC/navi/issues/3) | behoben |
| 3 | mittel | „Verlauf löschen“ ließ den gespeicherten Rückweg stehen. | [#4](https://github.com/delorienC/navi/issues/4) | behoben |
| 4 | mittel | Fehler wurden still verschluckt. | [#5](https://github.com/delorienC/navi/issues/5) | behoben für die Berechnung ohne Netz und die Straßendateien |
| 5 | mittel | Verkehrssymbole waren für Vorleseprogramme unsichtbar. | [#6](https://github.com/delorienC/navi/issues/6) | behoben, noch nicht mit einem Vorleseprogramm ausprobiert |
| 6 | mittel | Texte der Oberfläche standen verstreut im Code. | [#7](https://github.com/delorienC/navi/issues/7) | behoben |
| 7 | mittel | Format, Kommentare und tote Reste. | [#8](https://github.com/delorienC/navi/issues/8) | behoben |
| 8 | mittel | Tests liefen auf GitHub nicht von selbst. | [#9](https://github.com/delorienC/navi/issues/9) | behoben |
| 9 | mittel | Zwei große Klassen sind nicht wirklich aufgeteilt. | [#10](https://github.com/delorienC/navi/issues/10) | **bleibt offen** |
| 10 | niedrig | Kleinere Funde, gesammelt. | [#11](https://github.com/delorienC/navi/issues/11) | behoben, ein Punkt zurückgestellt |
| 11 | mittel | Ungenaue Angaben in den Texten. | [#12](https://github.com/delorienC/navi/issues/12) | behoben |
| 12 | niedrig | Bis Android 10 konnten andere Apps mit Speicherzugriff das Testprotokoll lesen. | keins | behoben, auf einem so alten Gerät nicht ausprobiert |

Funde zur Sicherheit stehen erst dann hier, wenn sie behoben sind. Darum hat Nr. 12 kein Issue.

Tabelle 4: Funde der zweiten Runde, alle behoben

| Nr. | Schwere | Fund | Gehört zu |
|---|---|---|---|
| 1 | hoch | Neun Tests scheiterten auf GitHub, weil sie einen festen Ordner vom eigenen Rechner erwarteten. | [#9](https://github.com/delorienC/navi/issues/9) |
| 2 | mittel | Eine Baustelle, die beim Beenden der App noch offen war, galt beim nächsten Start weiter. „Baustelle“ an einem anderen Ort änderte nur die alte. | [#2](https://github.com/delorienC/navi/issues/2) |
| 3 | niedrig | An drei weiteren Stellen verhinderte ein gescheitertes Speichern alle folgenden. | [#11](https://github.com/delorienC/navi/issues/11) |
| 4 | niedrig | Eine beschädigte Ortsliste legte die Suche auf dem Handy lahm, ohne Eintrag im Testprotokoll. | [#5](https://github.com/delorienC/navi/issues/5), [#11](https://github.com/delorienC/navi/issues/11) |
| 5 | niedrig | Der Datenschutz-Abschnitt verschwieg, dass Kartenbilder und Straßendaten auf dem Handy zeigen, wo man war. | [#12](https://github.com/delorienC/navi/issues/12) |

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

Entwürfe und Freigaben stehen unter demselben GitHub-Konto und entstanden innerhalb weniger Minuten. Bei [#3](https://github.com/delorienC/navi/issues/3) wurde der erste Entwurf nach Angelos Einwand überschrieben; die erste Fassung steht im Bearbeitungsverlauf. Die Funde der zweiten Runde wurden ohne eigenen Entwurf behoben.

## Was der Selbsttest nicht zeigt

- Gefahren wurde dafür nicht. Er sagt nichts darüber, wie sich Navi im Auto verhält.
- Das iPhone wurde nicht getestet, die App ist dafür noch nie gebaut worden.
- Fehler, für die Claude blind ist, können auch den Prüfern entgangen sein.
