// Program B: write-read race.
// The worker writes result AFTER sending, so main never learns about it.
package main

import "fmt"

var result int                                // Variable merkt sich letzten Write: last_w = w0

func main() {                                 // Thread T0 merkt sich bekannte Zugriffe: hb(T0) = { w0 }
	ch := make(chan int, 1)

	go func() {                               // Fork: Thread T1 kopiert das Set von T0 -> hb(T1) = { w0 }
		ch <- 1                               // 1. Send: T1 legt sein aktuelles Wissen { w0 } in den Channel
		result = 42                           // 2. T1 schreibt (erst NACH dem Send!):
		                                      //    Check: last_w ∈ hb(T1)? -> w0 ∈ { w0 } (OK)
		                                      //    Update: last_w = w1, hb(T1) = { w1 } (ersetzt w0)
	}()

	<-ch                                      // 3. Recv: T0 holt { w0 } aus dem Channel
	                                          //    hb(T0) = { w0 } ∪ { w0 } = { w0 } (w1 war noch nicht drin!)

	fmt.Println("result =", result)           // 4. T0 liest result:
	                                          //    Check: last_w ∈ hb(T0)? -> w1 ∈ { w0 }?
	                                          //    FEHLER: w1 fehlt im Set von T0 -> DATA RACE!
}
