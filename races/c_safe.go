// Program C: race-free, but heavily interleaved.
// N goroutines pass ownership of `shared` around a ring of channels.
// Each one reads and writes `shared` only while it holds the token,
// so every access is ordered by a send->receive edge.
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
				shared += id // safe: we own `shared` now
				next := (id + 1) % N
				if id == N-1 && r == Rounds-1 {
					done <- true
					return
				}
				ring[next] <- true // hand the token on
			}
		}(i)
	}
	ring[0] <- true // start the token at goroutine 0
	<-done
	fmt.Println("shared =", shared)
}
