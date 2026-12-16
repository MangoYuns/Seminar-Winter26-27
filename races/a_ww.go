// Program A: data race on counter.
// Two threads both increase counter, and nobody waits for the other first.
// At every step the program prints a vector clock [T1, T7]:
// "up to which step do I know T1, up to which step do I know T7?"
// The numbers 1-6 are the order of execution in a typical run.
package main

import (
	"fmt"
	"strconv"
)

var counter int

type VC [2]int // vector clock [T1, T7]

func main() {
	vc := VC{1, 0}                   // 1. T1 (main) startet:                   [1,0]
	show("T1", "start", vc)
	done := make(chan VC)

	go func(vc VC) {                 // 2. T7 wird gestartet und erbt die Uhr von T1
		vc[1]++                      //    T7 zählt sich selbst hoch:            [1,1]
		show("T7", "start", vc)
		counter++                    // 4. T7 ändert counter. T7 kennt T1 nur bis 1,
		                             //    T1 hat aber bei 2 geschrieben -> DATA RACE
		show("T7", "counter++", vc)
		done <- vc                   // 5. T7 meldet "fertig" und schickt seine Uhr mit
		vc[1]++
	}(vc)
	vc[0]++                          //    T1 zählt nach dem Start weiter:       [2,0]
	show("T1", "nach go", vc)

	counter++                        // 3. T1 ändert counter bei seinem Schritt 2
	show("T1", "counter++", vc)

	vc = join(vc, <-done)            // 6. T1 wartet auf T7, übernimmt dessen Uhr: [2,1] – zu spät
	show("T1", "nach recv", vc)
	fmt.Println("counter =", counter)
}

// show prints the clock in one line. Built-in print, not fmt:
// fmt synchronizes internally and could hide the race.
func show(who, what string, vc VC) {
	print(who + " " + what + ": vc = [" + strconv.Itoa(vc[0]) + "," + strconv.Itoa(vc[1]) + "]\n")
}

// join: on receive, take the larger value of each entry.
func join(a, b VC) VC {
	for i := range a {
		if b[i] > a[i] {
			a[i] = b[i]
		}
	}
	return a
}
