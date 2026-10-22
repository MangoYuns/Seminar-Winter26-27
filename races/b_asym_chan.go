// Program B: a race hidden behind channel communication.
// It *looks* synchronized: the worker sends on ch, main receives.
// But the worker writes `result` AFTER its send, so that write is not
// ordered before main's read. The send->receive edge only covers what
// happened before the send. The asymmetry: the sender learns nothing
// from the receiver, and the receiver learns nothing after the send.
package main

import "fmt"

var result int

func main() {
	ch := make(chan int, 1) // buffered: the send does not wait for main
	go func() {
		ch <- 1
		result = 42 // write after the send -> unordered with main's read
	}()
	<-ch
	fmt.Println("result =", result) // read -> RACE with the write above
}
