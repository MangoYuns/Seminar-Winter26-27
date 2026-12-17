# Data-Race-Erkennung in Go mit Vector Clocks

Seminar **Deadlock and Data Race Prediction**, Wintersemester 2026/27, Thema **T4**.

Dieses Repository zeigt an kleinen Go-Programmen, wie der eingebaute Race-Detector von Go
(`go run -race`, basierend auf ThreadSanitizer) Data Races mit **Vector Clocks** erkennt.
Jedes Testprogramm gibt dafür seine Vector Clock an jedem Schritt aus, sodass man direkt
sieht, warum ein Zugriff ein Race ist und ein anderer nicht.

Zum Vergleich dient [Grace](https://github.com/dfava/grace) von Daniel Fava und Martin Steffen,
ein Detektor, der statt Vector Clocks **Happens-Before-Sets** verwendet. Dieses Repository
ist ein Fork davon.

## Data Races

Ein **Data Race** liegt vor, wenn

1. zwei Threads auf **dieselbe Variable** zugreifen,
2. **mindestens einer schreibt** und
3. **nichts die Reihenfolge festlegt**, also keiner vom Zugriff des anderen „weiß“.

Ob ein Thread von etwas weiß, entscheidet sich über Synchronisation. In Go passiert das vor
allem beim Starten einer Goroutine und über Channels.

## Vector Clocks

### Die Idee

Jeder Thread führt eine Liste mit **einer Zahl pro Thread**. Bei zwei Threads T1 und T7 also
`[T1, T7]`. Die Liste beantwortet die Frage:

> Bis zu welchem Schritt weiß ich, was jeder Thread getan hat?

`[2,0]` heißt zum Beispiel: „Ich (T1) bin bei Schritt 2 und weiß von T7 noch gar nichts.“

### Die Regeln

| Ereignis | Was mit der Uhr passiert |
| :--- | :--- |
| **Thread starten** (`go func()`) | Der neue Thread bekommt eine Kopie der Uhr und zählt seinen eigenen Eintrag hoch. Der startende Thread zählt ebenfalls weiter. |
| **Senden** (`ch <- x`) | Die Nachricht trägt eine Kopie der Uhr des Senders mit. Danach zählt der Sender weiter. |
| **Empfangen** (`<-ch`) | Der Empfänger nimmt pro Eintrag das **Maximum** aus seiner Uhr und der Nachricht. |
| **Schreiben** einer Variable | Die Variable merkt sich, wer zuletzt geschrieben hat und bei welchem Schritt, z. B. „T1 bei 2“. |
| **Prüfen** bei jedem Zugriff | Ist mein Eintrag für den letzten Schreiber **≥** seinem Schritt? Wenn nein: **Data Race**. |

Die Uhren müssen dafür nicht gleich sein. Verglichen wird nur der eine Eintrag für den Thread,
der zuletzt geschrieben hat.

### Beispiel: Programm A

```go
var counter int

func main() {                   // 1. T1 startet:             vc(T1) = [1,0]
    done := make(chan bool)

    go func() {                 // 2. Fork: T7 erbt die Uhr:  vc(T7) = [1,1]
                                //    T1 zählt weiter:        vc(T1) = [2,0]
        counter++               // 4. T7 greift zu mit [1,1]: kennt T1 nur bis 1 < 2 -> DATA RACE
        done <- true            // 5. Send: Nachricht trägt [1,1]
    }()

    counter++                   // 3. T1 schreibt bei Schritt 2
    <-done                      // 6. Recv: vc(T1) = [2,1] (zu spät)
}
```

Die Nummern zeigen die Reihenfolge, in der es in einem typischen Lauf passiert:

| | T1 (main) | T7 (Goroutine) | Check |
| :--- | :--- | :--- | :--- |
| 1 | startet: `[1,0]` | | |
| 2 | startet T7, zählt weiter: `[2,0]` | erbt die Uhr: `[1,1]` | |
| 3 | `counter++`: Write bei Schritt **2** | | `counter` merkt sich „T1 bei 2“ |
| 4 | wartet bei `<-done` | `counter++` mit `[1,1]` | kennt T1 nur bis **1** < 2 → **Data Race** |
| 5 | | sendet „fertig“, Nachricht trägt `[1,1]` | |
| 6 | empfängt: `[2,1]` | | zu spät |

Das Race steckt von Anfang an im Code, weil keiner auf den anderen wartet. **Erkannt** wird es
erst beim zweiten Zugriff, weil erst dann ein fremder Write da ist, den man kennen müsste.
Kommt T7 zuerst dran, ist es umgekehrt: T1 kennt T7 nur bis 0 < 1, ebenfalls ein Race.
Ohne Race wäre es, wenn T1 erst `<-done` abwartet und dann `counter++` ausführt.

### Die Warnung von Go lesen

```sh
go run -race races/a_ww.go
```

```
T1 start: vc = [1,0]
T1 nach go: vc = [2,0]
T1 counter++: vc = [2,0]
T7 start: vc = [1,1]
==================
WARNING: DATA RACE
Read at 0x000000600850 by goroutine 7:
  main.main.func1()
      a_ww.go:25

Previous write at 0x000000600850 by main goroutine:
  main.main()
      a_ww.go:34

Goroutine 7 (running) created at:
  main.main()
      a_ww.go:22
==================
T7 counter++: vc = [1,1]
T1 nach recv: vc = [2,1]
counter = 2
Found 1 data race(s)
```

| Teil der Warnung | Bedeutung |
| :--- | :--- |
| `Read at … by goroutine 7`, Zeile 25 | T7 greift auf `counter` zu |
| `Previous write at … by main goroutine`, Zeile 34 | T1 hat vorher geschrieben |
| `Goroutine 7 created at`, Zeile 22 | hier wurde T7 gestartet |

Dieselbe Adresse, ein Write, zwei Threads und keiner weiß vom anderen: Das ist ein Data Race.
Die `vc`-Zeilen zeigen den Grund: T7 hat `[1,1]`, der Write von T1 war bei Schritt 2.

Dass Go „Read“ meldet, liegt daran, dass `counter++` erst liest und dann schreibt.
Welcher Thread zuerst dran ist, kann sich von Lauf zu Lauf ändern; es bleibt dasselbe Race.

## Testprogramme

| Programm | Was passiert | Was die Vector Clock zeigt | Ergebnis |
| :--- | :--- | :--- | :--- |
| [`races/a_ww.go`](races/a_ww.go) | zwei Goroutinen erhöhen `counter`, main wartet zu spät | T7 kennt T1 nur bis 1, Write bei 2 | **Race** |
| [`races/b_wr.go`](races/b_wr.go) | Worker schreibt `result` erst **nach** dem Senden | über den Channel kam nur T7 bis 1, Write bei 2 | **Race** |
| [`races/c_safe.go`](races/c_safe.go) | Token-Ring über 4 Goroutinen, nur der Token-Halter greift zu | jeder kennt den Schritt seines Vorgängers | kein Race |

Ausführen unter Linux/WSL oder unter Windows (dort braucht `-race` einen C-Compiler und `CGO_ENABLED=1`):

```sh
go run -race races/a_ww.go
go run -race races/b_wr.go
go run -race races/c_safe.go
```

Die Vector Clocks in den Programmen werden **von Hand** nach denselben Regeln mitgeführt wie in
ThreadSanitizer, denn die internen Uhren von TSan gibt Go nicht heraus. Die Ausgabe nutzt
bewusst das eingebaute `print` statt `fmt`, weil `fmt` intern synchronisiert und das Race
sonst verdecken könnte.

## Vergleich: Vector Clocks vs. Happens-Before-Sets (Grace)

Grace stellt dieselbe Frage („Weiß ich von der letzten Änderung?“), speichert das Wissen aber
anders: nicht als Zahl pro Thread, sondern als Menge der konkreten Zugriffe.

| | Vector Clocks (Go `-race`) | HB-Sets (Grace) |
| :--- | :--- | :--- |
| Was ein Thread speichert | eine Zahl pro Thread | die konkreten Zugriffe, die er kennt |
| Race-Check | eigener Eintrag für den Schreiber ≥ Schritt des Writes | letzter Write ∈ eigenes Set |
| Synchronisation | Maximum pro Eintrag | Vereinigung der Sets |
| Speicher | O(T), wächst nur | Worst Case O(V·T), schrumpft durch Garbage Collection |
| Beendete Threads | bleiben in der Uhr | können entfernt werden |

### Beide Detektoren auf demselben Lauf

`grace_go.sh` führt ein Go-Programm einmal aus und wertet den Lauf mit Go `-race` und mit Grace aus
(Linux/WSL, einmalig `bash setup_tsan.sh`; baut Go 1.14.15 mit gepatchtem ThreadSanitizer nach
`~/grace-toolchain`):

```sh
./grace_go.sh races/a_ww.go
```

```
=== races/a_ww.go
  program output: counter = 2
  Go -race:       RACE (1 report(s))
  Grace:          RACE: write-read on main.counter; write-write on main.counter
```

Bei allen drei Testprogrammen kommen beide zum selben Ergebnis. Vollständige Logs:
`traces/<name>.tsan.txt` und `traces/<name>.grace.txt`. Wie Grace Schritt für Schritt arbeitet,
zeigt `cd src && python traces.py B` (handgeschriebene Abläufe, liest die `.go`-Dateien nicht).

## Aufbau

```
races/                    Testprogramme mit Vector-Clock-Ausgabe
präsentation.md           Folien
grace_go.sh               Go-Programm mit Go -race und Grace prüfen
setup_tsan.sh             einmalige Einrichtung für grace_go.sh (Linux/WSL)
src/grace.py              Grace-Engine (HB-Sets) mit Telemetrie
src/t2g.py                übersetzt die TSan-Ausgabe in Grace-Events
src/tsan_patch.diff       Patch für ThreadSanitizer (aus Grace)
src/traces.py             handgeschriebene Abläufe von A–C für Grace
```

`grace_go.sh` schreibt die vollständigen Logs eines Laufs nach `traces/` (nicht im Repository).

## Grenzen

- **Nur der ausgeführte Lauf:** Vector Clocks und HB-Sets prüfen nur, was tatsächlich passiert ist.
  Ein Race, das in einem Lauf nicht vorkommt oder durch zufällige Synchronisation verdeckt wird,
  wird nicht gemeldet.
- **Grace** kennt nur Channels: `close`, `select`, `sync.Mutex` und `sync.WaitGroup` werden nicht
  berücksichtigt. `grace_go.sh` braucht Go 1.14, weil neuere Versionen Channel-Operationen anders
  an ThreadSanitizer melden.

## Technische Details

- **Go 1.14.15:** Ab Go 1.16 meldet der Go-Runtime Channel-Operationen anders an ThreadSanitizer
  (`__tsan_release_acquire`), das versteht `t2g.py` nicht.
- **ThreadSanitizer:** `setup_tsan.sh` nimmt LLVM/compiler-rt auf Stand `080d046c91d2`
  (März 2020), auf den `src/tsan_patch.diff` von Grace passt, und baut daraus die Race-Runtime für Go.
- **Änderungen an `src/t2g.py`:** Upstream stürzt bei ungepufferten Channels ab. Diese werden jetzt
  erkannt und als Nachricht plus Rückmeldung an Grace weitergegeben, sodass beide Seiten
  voneinander erfahren. Außerdem ignoriert `t2g.py` Programmausgaben, die sich zwischen die
  TSan-Zeilen schieben.
- **Telemetrie in `src/grace.py`:** zeigt nach jedem Schritt die HB-Sets aller Threads
  (abschalten mit `GRACE_TELEMETRY=0`).

## Quellen

- D. Fava, M. Steffen: *Ready, set, Go! Data-race detection and the Go language*,
  SBMF 2019, [arXiv:1910.12643](https://arxiv.org/abs/1910.12643)
- D. Fava: *Finding and fixing a mismatch between the Go memory model and data-race detector*, SEFM 2020
- Grace: [github.com/dfava/grace](https://github.com/dfava/grace)

## Lizenz

Grace: Copyright (c) 2020 Daniel S. Fava
