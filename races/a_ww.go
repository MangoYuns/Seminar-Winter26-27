// Program A: write-write race.
// Both goroutines increment counter; main waits too late.
package main

import "fmt"

var counter int                               // Variable merkt sich letzten Write: last_w = w0

func main() {                                 // Thread T0 merkt sich bekannte Zugriffe: hb(T0) = { w0 }
	done := make(chan bool)

	go func() {                                // Fork: T1 kopiert das Wissen -> hb(T1) = { w0 }
		counter++                              // 1. T1 schreibt:
		                                       //    Check: last_w ∈ hb(T1)? -> w0 ∈ { w0 } (OK)
		                                       //    Update: last_w = w1, hb(T1) = { w1 } (ersetzt w0)
		done <- true                           // (Send: legt { w1 } in den Channel – kommt für T0 zu spät)
	}()

	counter++                                 // 2. T0 schreibt:
	                                          //    Check: last_w ∈ hb(T0)? -> w1 ∈ { w0 }?
	                                          //    FEHLER: w1 fehlt im Set von T0 -> DATA RACE!

	<-done                                    // (Recv: kommt zu spät – erst hier würde T0 { w1 } erhalten)
	fmt.Println("counter =", counter)
}
