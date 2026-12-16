# Vector Clocks vs. HB Sets - Inside the Python "Grace" Engine


## Statische vs. Dynamische Analyse

| | Statisch | Dynamisch (Grace, TSan) |
| :--- | :--- | :--- |
| **Abdeckung** | Alle möglichen Pfade | Nur ausgeführter Trace |
| **Vorteil** | Findet seltene Pfade, kein Laufzeit-Overhead | Kaum False Positives (echte Laufzeit-Zugriffe) |
| **Nachteil** | **False Positives** (Laufzeitwerte & Pointer-Ziele oft unbekannt) | **False Negatives** (nur ein Schedule / zufällige HB-Kanten) + Laufzeit-Overhead |

---

## Beispiel A: Write-Write Race (`a_ww.go`)

*Zwei Goroutinen erhöhen `counter` (`0x5ff038`) ohne vorherige Synchronisation.*

```go
var counter int                 // Speicheradresse: 0x5ff038

func main() {                   // Thread 1
    done := make(chan bool)

    go func() {                 // Fork -> Thread 7
        counter++               // 2. Read + Write (unsynchronisiert)
        done <- true            // Send (kommt für Thread 1 zu spät)
    }()

    counter++                   // 1. Read + Write durch Thread 1
    <-done                      // Recv (wartet erst danach)
}
```

* **Ablauf in diesem Lauf:** Thread 1 führt `counter++` zuerst aus und wartet bei `<-done`, danach greift Thread 7 auf `counter` zu.

---

## Grundprinzip: Vector Clocks (Go `-race` / TSan)

*Jeder Thread führt eine Uhr mit einem Zähler pro Thread: Bis zu welchem Schritt kenne ich jeden Thread?*

- **Format:** `vc(T1) = [T1, T7]`, z. B. `[2,0]` = „ich bin bei Schritt 2 und kenne T7 noch gar nicht“
- **Fork (`go`):** Kind erbt die Uhr des Elternthreads, beide zählen ihren eigenen Eintrag hoch
- **Send → Recv:** Nachricht trägt die Uhr des Senders mit, Empfänger nimmt pro Eintrag das **Maximum**
- **Variable:** merkt sich den letzten Write als *Thread bei Schritt* (z. B. `T1 bei 2`)
- **Check bei Zugriff:** eigener Eintrag für den Schreiber ≥ Schritt des Writes? Sonst → **Data Race**
- Die Uhren müssen **nicht gleich** sein – verglichen wird nur dieser eine Eintrag

---

## Vector Clocks im Code (`a_ww.go`)

*Format der Uhr: `[T1, T7]` – die Nummern 1–6 zeigen die Ausführungsreihenfolge in diesem Lauf*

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

* T1 kommt bei Schritt 3 zuerst, das Race wird erst beim zweiten Zugriff in Schritt 4 erkannt
* Im Programm wird die Uhr von Hand mitgeführt und an jedem Schritt ausgegeben – nach denselben Regeln wie in TSan

---

## Ablauf zeitlich (`a_ww.go`)

| | T1 (main) | T7 (Goroutine) | Check |
| :--- | :--- | :--- | :--- |
| 1 | startet: `[1,0]` | | |
| 2 | `go func()`, zählt weiter: `[2,0]` | erbt die Uhr: `[1,1]` | |
| 3 | `counter++`: Write bei Schritt **2** | | `counter` merkt sich „T1 bei 2“ |
| 4 | wartet bei `<-done` | `counter++` mit `[1,1]` | kennt T1 nur bis **1** < 2 → **Data Race** |
| 5 | | `done <- true`: Nachricht trägt `[1,1]` | |
| 6 | empfängt: `[2,1]` | | zu spät |

* Das Race steckt von Anfang an im Code (keine Synchronisation zwischen den beiden `counter++`), **erkannt** wird es erst in Schritt 4
* Kommt T7 zuerst, ist es umgekehrt: T1 kennt T7 nur bis 0 < 1 → ebenfalls Race

---

## Vector Clocks im Lauf: Ausgabe (`go run -race races/a_ww.go`)

```text
T1 start: vc = [1,0]
T1 nach go: vc = [2,0]
T1 counter++: vc = [2,0]                              // T1 schreibt bei Schritt 2
T7 start: vc = [1,1]
==================
WARNING: DATA RACE
Read at 0x000000600850 by goroutine 7:                // Zugriff von T7 ...
  main.main.func1()
      a_ww.go:25

Previous write at 0x000000600850 by main goroutine:   // ... auf einen Write von T1, den T7 nicht kennt
  main.main()
      a_ww.go:34

Goroutine 7 (running) created at:                     // hier wurde T7 gestartet (go func)
  main.main()
      a_ww.go:22
==================
T7 counter++: vc = [1,1]                              // T7 kennt T1 nur bis 1 < 2 -> Race
T1 nach recv: vc = [2,1]                              // erst jetzt erfährt T1 von T7 – zu spät
counter = 2
Found 1 data race(s)
```

- **Warum ein Data Race?** gleiche Adresse (`counter`), mindestens ein Write, zwei Threads, und keine Happens-Before-Kante (der Uhr-Check schlägt fehl)
- Die Reihenfolge kann je Lauf wechseln (dann `Read … by main goroutine`), das Race bleibt dasselbe

---

## Grundprinzip: Happens-Before Sets im Trace (`a_ww.go`)

*Jeder Thread speichert die jeweils jüngsten Lese- und Schreibzugriffe, die kausal vor ihm stattgefunden haben.*

<pre><code>grace: go <span style="color:#4dabf7">1</span> <span style="color:#ffe066">7</span>                                  <span style="color:#868e96">// Fork: Thread 7 kopiert hb(1)</span>
  <span style="color:#66d9e8">[Var counter]</span> last_w = <span style="color:#da77f2">('w', 1155, '0x5ff038')</span>, rds = {}
                         <span style="color:#da77f2">▲ Init-Write (Op, ID, Var)</span>
  <span style="color:#4dabf7">[Thread 1]</span>    hb(1)  = { <span style="color:#da77f2">('w', 1155, '0x5ff038')</span> }
  <span style="color:#ffe066">[Thread 7]</span>    hb(7)  = { <span style="color:#da77f2">('w', 1155, '0x5ff038')</span> }

grace: <span style="color:#4dabf7;font-weight:bold">read 1</span> 0x5ff038                         <span style="color:#868e96">// 1. Read auf counter (0x5ff038)</span>
  Check: last_w ∈ <span style="color:#4dabf7">hb(1)</span>? <span style="color:#51cf66">✓</span>                     <span style="color:#868e96">// ('w', 1155, '0x5ff038') bekannt</span>
  -> <span style="color:#4dabf7">Thread 1</span> Gesamt-HB-Size: <span style="color:#ff922b">815</span>              <span style="color:#868e96">// +1 durch neuen Read</span>
  -> <span style="color:#4dabf7">hb(1)</span>: HB([<span style="color:#51cf66">('r', 1156, '0x5ff038')</span>, <span style="color:#da77f2">('w', 1155, '0x5ff038')</span>])
  <span style="color:#66d9e8">[Var counter]</span> last_w = <span style="color:#da77f2">('w', 1155, '0x5ff038')</span>, rds = { <span style="color:#51cf66">('r', 1156, '0x5ff038')</span> }

grace: <span style="color:#4dabf7;font-weight:bold">write 1</span> 0x5ff038                        <span style="color:#868e96">// 2. Write setzt neues last_w</span>
  Check: last_w ∈ <span style="color:#4dabf7">hb(1)</span>? <span style="color:#51cf66">✓</span> &amp; rds ⊆ <span style="color:#4dabf7">hb(1)</span>? <span style="color:#51cf66">✓</span>    <span style="color:#868e96">// Write + alle Reads bekannt</span>
  -> <span style="color:#4dabf7">Thread 1</span> Gesamt-HB-Size: <span style="color:#ff922b">814</span>              <span style="color:#ff922b">// GC: neuer Write ersetzt alte Einträge</span>
  -> <span style="color:#4dabf7">hb(1)</span>: HB([<span style="color:#da77f2">('w', 1157, '0x5ff038')</span>])
  <span style="color:#66d9e8">[Var counter]</span> last_w = <span style="color:#da77f2">('w', 1157, '0x5ff038')</span>, rds = {}

grace: <span style="color:#ffe066;font-weight:bold">write 7</span> 0x5ff038                        <span style="color:#868e96">// 3. Write von Thread 7</span>
  Check: last_w ∈ <span style="color:#ffe066">hb(7)</span>? <span style="color:#ff6b6b">✗</span>                     <span style="color:#ff6b6b">// ('w', 1157, '0x5ff038') fehlt -> Data Race!</span>
<span style="color:#ff6b6b">grace: (ERR) Data race, write-write 7 0x5ff038</span>
  erwartet (last_w): <span style="color:#da77f2">('w', 1157, '0x5ff038')</span>
  <span style="color:#ffe066">hb(7)</span>:             HB([<span style="color:#da77f2">('w', 1155, '0x5ff038')</span>])</code></pre>

- **Check:** vor Read `last_w ∈ hb(Thread)`, vor Write zusätzlich `rds ⊆ hb(Thread)`
- **Synchronisation (`send` → `recv`):** `hb(Empfänger) = hb(Empfänger) ∪ hb(Sender)` + **GC** hält die Set-Größe kompakt

---

## False Negative: Lock-Beispiel (`d_lock_fn.go`)

*`x` ist **nicht** durch das Lock geschützt → echtes Data Race im Code!*

```go
var x int
lock := make(chan bool, 1)
lock <- true                              // Channel-Mutex: <-lock = Lock, lock<- = Unlock

/* Thread 1 (T7) */                       // Thread 2 (T8)
go func() {                               go func() {
    x = 1             /* w1 */                time.Sleep(10 * time.Millisecond)
    <-lock            /* Lock() */            <-lock        // Lock() -> erbt { w1 }!
    lock <- true      /* Unlock() */          lock <- true  // Unlock()
}()                                           x = 2         // w1 ∈ hb(T8) -> KEIN RACE
                                          }()
```

---

## Warum Grace das Race übersieht (Telemetrie)

```text
grace: write 7 0x5ff038          // T7 schreibt x = 1 (w1156)
grace: send  7 0xc00009c060      // T7 Unlock -> legt { w1156 } in Channel
grace: recv  8 0xc00009c060      // T8 Lock   -> übernimmt { w1156 }
grace: write 8 0x5ff038          // T8 schreibt x = 2 (w1157) -> KEIN RACE!
```

- **Mögliches Race:** Durchläuft T8 das Lock zuerst (bevor T7 sein Unlock erreicht), schreiben `x = 1` und `x = 2` unsynchronisiert gegeneinander (**Write-Write Race**)
- **Ursache des False Negative:** Zufällige HB-Kante (`x = 1 ≺ Unlock ≺ Lock ≺ x = 2`) verdeckt das Race im beobachteten Lauf

---

## Vergleich: Vector Clocks vs. HB-Sets

| | Vector Clocks (TSan) | Happens-Before Sets (Grace) |
| :--- | :--- | :--- |
| **Speicher** | $O(T)$ | Worst-Case $O(V \times T)$, mit GC klein |
| **Beendete Threads** | Bleiben dauerhaft im Array | Können bereinigt werden |
| **Historie** | Nur Zahlenwerte | Konkrete Zugriffs-Tupel (Kausalität sichtbar) |
| **Race-Check** | Eintrag für den Schreiber ≥ Schritt des Writes | `last_w ∈ hb(Thread)` (+ `rds ⊆ hb` bei Write) |
| **Synchronisation** | Maximum pro Eintrag | Vereinigung der Sets |
