// Program B: write-read race.
// The worker writes result AFTER sending, so main never learns about it.
// The vc prints show a hand-kept vector clock [T1, T7] at each step
// (T1 = main, T7 = goroutine, named as in the Grace trace).
package main

import (
	"fmt"
	"strconv"
)

var result int

// VC: Vector Clock [T1, T7]. Eintrag i = bis zu welchem Schritt man Thread i kennt.
type VC [2]int

func main() {                                 // Thread T1 (main)
	vc := VC{1, 0}                            // T1 startet bei Schritt 1              -> vc(T1) = [1,0]
	show("T1", "start", vc)
	ch := make(chan VC, 1)                    // der Channel trägt die Uhr des Senders mit

	go func(vc VC) {                          // Fork: T7 erbt die Uhr von T1
		vc[1]++                               // T7 startet bei Schritt 1              -> vc(T7) = [1,1]
		show("T7", "start", vc)
		ch <- vc                              // 1. Send: Nachricht trägt [1,1]
		vc[1]++                               // nach dem Senden zählt T7 weiter        -> vc(T7) = [1,2]
		result = 42                           // 2. T7 schreibt bei Schritt 2 (erst NACH dem Send!)
		show("T7", "result = 42", vc)
	}(vc)
	vc[0]++                                   // nach dem Fork zählt T1 weiter          -> vc(T1) = [2,0]
	show("T1", "nach go", vc)

	vc = join(vc, <-ch)                       // 3. Recv: Maximum aus [2,0] und [1,1]  -> vc(T1) = [2,1]
	show("T1", "nach recv", vc)               //    T1 kennt T7 jetzt bis Schritt 1

	fmt.Println("result =", result)           // 4. T1 liest result:
	                                          //    letzter Write: T7 bei Schritt 2, T1 kennt T7 nur bis 1
	                                          //    1 < 2 -> DATA RACE
	show("T1", "liest result", vc)
}

// show gibt die Uhr aus. Absichtlich das eingebaute print und nicht fmt:
// fmt synchronisiert intern und könnte so das Race verdecken.
func show(who, what string, vc VC) {
	print(who + " " + what + ": vc = [" + strconv.Itoa(vc[0]) + "," + strconv.Itoa(vc[1]) + "]\n") // eine Zeile am Stück
}

// join: beim Empfangen pro Eintrag das Maximum nehmen.
func join(a, b VC) VC {
	for i := range a {
		if b[i] > a[i] {
			a[i] = b[i]
		}
	}
	return a
}
