// Program C: no race.
// A token goes around a ring of goroutines; only the holder touches shared.
package main

import "fmt"

const N = 4
const Rounds = 50

var shared int

func main() {
	ring := make([]chan bool, N)
	for i := range ring {
		ring[i] = make(chan bool)
	}
	done := make(chan bool)
	for i := 0; i < N; i++ {
		go func(id int) {
			for r := 0; r < Rounds; r++ {
				<-ring[id]   // take the token
				shared += id // safe: we hold the token
				next := (id + 1) % N
				if id == N-1 && r == Rounds-1 {
					done <- true
					return
				}
				ring[next] <- true // pass the token on
			}
		}(i)
	}
	ring[0] <- true // start the token
	<-done
	fmt.Println("shared =", shared)
}
