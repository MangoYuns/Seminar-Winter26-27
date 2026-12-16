// Program C: no race.
// A token goes around a ring of goroutines; only the holder touches shared.
// The vc prints show a hand-kept vector clock [T0, T1, T2, T3, T4]
// (T0 = main, T1..T4 = goroutines id 0..3) for the first PrintRounds rounds.
package main

import (
	"fmt"
	"strconv"
)

const N = 4
const Rounds = 50
const PrintRounds = 1 // nur die ersten Runden ausgeben, sonst 200 Zeilen

var shared int

// VC: Vector Clock, Eintrag i = bis zu welchem Schritt man Thread i kennt.
type VC [N + 1]int

func main() {
	vc := VC{1}                       // VC: T0 startet bei Schritt 1
	ring := make([]chan VC, N)        // die Channels tragen die Uhr des Senders mit
	for i := range ring {
		ring[i] = make(chan VC)
	}
	done := make(chan VC)
	for i := 0; i < N; i++ {
		go func(id int, vc VC) {
			me := id + 1              // Index dieser Goroutine in der Uhr
			vc[me]++                  // VC: erbt die Uhr von T0, startet bei 1
			for r := 0; r < Rounds; r++ {
				vc = join(vc, <-ring[id]) // take the token (and the clock of the previous holder)
				shared += id              // safe: we hold the token
				if r < PrintRounds {
					show(me, "shared += id", vc)
				}
				next := (id + 1) % N
				if id == N-1 && r == Rounds-1 {
					done <- vc
					return
				}
				ring[next] <- vc // pass the token on
				vc[me]++         // VC: nach dem Senden weiterzaehlen
			}
		}(i, vc)
		vc[0]++ // VC: nach jedem Fork zaehlt T0 weiter
	}
	ring[0] <- vc // start the token
	vc[0]++
	vc = join(vc, <-done)
	show(0, "nach done", vc)
	fmt.Println("shared =", shared)
}

// show gibt die Uhr aus. Absichtlich das eingebaute print und nicht fmt:
// fmt synchronisiert intern und koennte so ein Race verdecken.
func show(me int, what string, vc VC) {
	line := "T" + strconv.Itoa(me) + " " + what + ": vc = ["
	for i, v := range vc {
		if i > 0 {
			line += ","
		}
		line += strconv.Itoa(v)
	}
	print(line + "]\n") // eine Zeile am Stueck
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
