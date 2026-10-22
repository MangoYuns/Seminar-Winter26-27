# Step 4: Evaluation

## Starting points

- Memory, worst case: vector clocks are O(tau) per thread (tau = number
  of threads); HB sets are O(nu * tau) per thread (nu = number of shared
  variables). An HB set stores individual accesses; a clock tick lumps
  all accesses between two synchronizations together.
- But vector clocks only grow (an entry per thread ever seen), while HB
  sets shrink back after gc.
- Engineering: TSan works on locks (acquire/release) and shadow memory,
  and is tuned C++. Grace is a Python prototype and treats channels as
  first-class.

## TODO

- Scaling experiment: vary goroutines and shared variables in
  `traces.py`, record max |HB| and run time.
- Answer: why have HB sets been overlooked?
