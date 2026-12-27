# Wie Navi aufgebaut ist

Stand: 27.12.2026, aus dem Code abgelesen. Fünf Diagramme: die Teile der App, die Steuerung, der Weg einer Position, die Parkplatzsuche und die Straßendaten.

## 1. Die Teile (UML-Paketdiagramm)

Drei Schichten: Oberfläche, Logik, Dienste. Die Zahl am Pfeil sagt, wie oft Dateien des einen Teils Dateien des anderen einbinden.

```mermaid
flowchart TD
    subgraph Oberflaeche["Oberfläche"]
        S["screens<br/>Karte, Sprachbefehle"]
        W["widgets<br/>Anzeigen und Knöpfe"]
    end
    subgraph Logik
        L["logic<br/>Abläufe und Entscheidungen"]
        G["logic/game<br/>gemerkte Schilder"]
    end
    subgraph Dienste
        D["services<br/>Netz, GPS, Sprache, Speicher"]
        O["services/offline<br/>Routen auf dem Handy"]
        M["services/own_map<br/>gezeichnete Karte"]
        P["services/phone_search<br/>Suche auf dem Handy"]
        R["services/road_data<br/>Straßendateien"]
    end
    S -->|21| W
    S -->|13| L
    W -->|127| L
    W -->|46| D
    L -->|25| G
    G -->|8| L
    L -->|162| D
    L --> O
    L --> P
    L --> R
    D --> O
    D --> M
    D --> R
    P --> M
    P --> R
    D -.->|"13, falsche Richtung"| L
    P -.->|"2, falsche Richtung"| L
```

Nicht gezeichnet: `texts*.dart` (alle Texte) und `models.dart` (Datenklassen), die fast jeder Teil nutzt, und einzelne Verweise innerhalb der Dienste.

**Was daran nicht sauber ist:** An den gestrichelten Pfeilen kennen Dienste die Logik. Das sind vor allem der Speicher (`storage_service.dart`) und die Spracherkennung (`speech_listener.dart`). `logic` und `logic/game` kennen sich gegenseitig.

## 2. Die Steuerung (UML-Klassendiagramm)

`NaviController` nimmt jede Position entgegen und gibt sie an die Teile weiter. Die Oberfläche hört auf ihn und zeichnet neu. Gezeigt sind nur die wichtigsten Teile.

```mermaid
classDiagram
    class NaviController {
        +applyPosition(pos)
        +startNavigation()
        +stopNavigation()
        +goOn(route)
    }
    class NavigationSession {
        +begin(route)
        +reroute()
        +end()
    }
    class NavigationEngine {
        +update(pos) NavState
        +needsReroute bool
    }
    class Rerouter {
        +attempt() routes
    }
    class DestinationPlanner {
        +calculateRoute()
        +routes
    }
    class RoutingService {
        +route(from, to)
        +wished(from, to, wishes)
    }
    class OfflineRouter {
        +route(from, to)
        +options(from, to)
    }
    class SpeedWatch
    class TrafficWatch
    class ParkingWays
    class FreeDriveControl
    class VoiceControl
    class SpeechListener {
        <<abstract>>
    }

    NaviController *-- DestinationPlanner : Ziel und Routen
    NaviController *-- NavigationSession : laufende Fahrt
    NaviController *-- SpeedWatch : Tempolimits
    NaviController *-- TrafficWatch : Stau und Sperrungen
    NaviController *-- ParkingWays : Parkplatzsuche
    NaviController *-- FreeDriveControl : Fahrt ohne Ziel
    NaviController *-- VoiceControl : Sprachbefehle
    NavigationSession o-- NavigationEngine : je Route eine
    NavigationSession --> Rerouter
    ParkingWays --> NaviController
    Rerouter --> RoutingService
    DestinationPlanner --> RoutingService
    RoutingService o-- OfflineRouter : wenn der Server schweigt
    VoiceControl --> SpeechListener
```

## 3. Eine Position kommt an, und das Auto ist abgebogen (UML-Sequenzdiagramm)

So entsteht eine neue Route. Gezeigt ist der häufigste Fall: mit dem Auto, Wunsch „Schnellste“.

```mermaid
sequenceDiagram
    participant GPS as GpsTracker
    participant C as NaviController
    participant E as NavigationEngine
    participant S as NavigationSession
    participant R as Rerouter
    participant D as RoutingService
    participant H as OfflineRouter

    GPS->>C: applyPosition(pos)
    C->>E: update(pos)
    E-->>C: NavState, neben der Route
    C->>E: needsReroute?
    E-->>C: ja, mehrere Positionen daneben
    C->>S: reroute()
    S->>R: attempt()
    R->>D: Server fragen
    alt Antwort innerhalb von 1 s
        D-->>R: Routen
    else Server schweigt
        R->>D: wished() auf dem Handy
        D->>H: rechnen, Rückweg meiden
        H-->>R: Route
        Note over R: Die erste brauchbare Antwort zählt
    end
    alt Route gefunden
        R-->>S: neue Route
        S->>E: neue NavigationEngine mit der Route
    else nichts gefunden
        R-->>S: nichts
        Note over S: Alte Route bleibt, nächster Versuch nach 8, 16, 32 s
    end
    C-->>C: Oberfläche zeichnet neu
```

## 4. Parkplatz suchen ohne Ziel (UML-Zustandsdiagramm)

```mermaid
stateDiagram-v2
    state "Fährt" as Faehrt
    [*] --> Aus
    Aus --> Sucht: P gedrückt
    Sucht --> Aus: nichts in der Nähe
    Sucht --> Faehrt: Wege gefunden, wahrscheinlichster blau
    Faehrt --> Faehrt: in einen grauen Weg eingebogen, er wird blau
    Faehrt --> Sucht: alle Wege verlassen
    Faehrt --> Angekommen: Parkplatz erreicht
    Angekommen --> Sucht: weitergefahren, war wohl voll
    Angekommen --> Aus: 20 s nach der Ankunft
    Faehrt --> Aus: 60 s neben einem Parkplatz gestanden
    Faehrt --> Aus: noch einmal P
    Aus --> [*]
```

Vorbeigefahrene Parkplätze merkt sich Navi. Es bietet sie erst wieder an, wenn es sonst keinen gibt.

## 5. Woher die Straßendaten kommen (Datenflussdiagramm)

```mermaid
flowchart LR
    OSM[("OpenStreetMap-Auszug<br/>je Bundesland")] --> T["Skripte in tool/<br/>auf dem Rechner"]
    T --> RO[("*.roads<br/>Straßen")]
    T --> LA[("*.land<br/>Kartenbild")]
    T --> PU[("points, scenery, parking …<br/>Ampeln, Sehenswertes, Parkplätze")]
    RO --> RT["OfflineRouter<br/>Routen"]
    RO --> SU["PhoneSearch<br/>Orte und Straßen"]
    LA --> KA["OwnMap<br/>Karte ohne Netz"]
    LA --> SU
    PU --> SR["Schönste Route, Parkplatzsuche,<br/>Ampeln auf der Karte"]
```

Die Dateien selbst liegen nicht im Repo, siehe [assets/roads/README.md](../assets/roads/README.md).
