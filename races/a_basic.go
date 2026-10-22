// Program A: a plain data race on an unprotected variable.
// Two goroutines increment `counter` with no synchronization at all.
package main

import "fmt"

var counter int

func main() {
	done := make(chan bool)
	go func() {
		counter++ // write in goroutine 1
		done <- true
	}()
	counter++ // write in main, concurrent with the one above -> RACE
	<-done
	fmt.Println("counter =", counter)
}
