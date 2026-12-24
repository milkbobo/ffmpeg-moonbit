/// MoonBit port of FFmpeg 9.0.3 libavcodec/ffv1enc.c, Copyright (c) 2003-2016
/// Michael Niedermayer <michaelni@gmx.at>, LGPL-2.1-or-later. Distributed
/// without warranty. See LICENSE.md.

///|
/// Observed range bits from the first pass, by probability state and context.
pub struct Ffv1PassStats {
  priv bits : Int
  priv coder : Int
  priv transitions : FixedArray[Int64]
  priv contexts : Array[FixedArray[Int64]]
  priv mut gops : Int
}

///|
fn new_pass_stats(bits : Int, coder : Int, counts : FixedArray[Int]) -> Ffv1PassStats {
  {
    bits,
    coder,
    transitions: FixedArray::make(512, 0L),
    contexts: [
      FixedArray::make(counts[0] * @dec.CONTEXT_SIZE * 2, 0L),
      FixedArray::make(counts[1] * @dec.CONTEXT_SIZE * 2, 0L),
    ],
    gops: 0,
  }
}

///|
/// Return the first-pass observations accumulated by this encoder.
pub fn Ffv1Encoder::pass_stats(self : Ffv1Encoder) -> Ffv1PassStats? {
  self.pass1_stats
}

///|
fn transition_cost(
  counts : FixedArray[Int64],
  costs : FixedArray[Double],
  old : Int,
  new : Int,
) -> Double {
  (counts[old * 2] + counts[(256 - old) * 2 + 1]).to_double() *
    costs[256 - new] +
  (counts[old * 2 + 1] + counts[(256 - old) * 2]).to_double() *
    costs[new]
}

///|
fn optimize_transitions(
  transitions : FixedArray[Int],
  original_counts : FixedArray[Int64],
  costs : FixedArray[Double],
) -> Unit {
  let counts = FixedArray::makei(512, fn(i) { original_counts[i] })
  let mut changed = true
  while changed {
    changed = false
    for lower in 12..<244 {
      for upper in (lower + 1)..<Int::min(lower + 4, 245) {
        if lower == 128 || upper == 128 {
          continue
        }
        let current = transition_cost(counts, costs, lower, lower) +
          transition_cost(counts, costs, upper, upper)
        let swapped = transition_cost(counts, costs, lower, upper) +
          transition_cost(counts, costs, upper, lower)
        if current - swapped <= current * 1.0e-14 {
          continue
        }
        let pairs = if lower == 256 - upper {
          [(lower, upper)]
        } else {
          [(lower, upper), (256 - lower, 256 - upper)]
        }
        for (a, b) in pairs {
          let next = transitions[a]
          transitions[a] = transitions[b]
          transitions[b] = next
          for bit in 0..<2 {
            let count = counts[a * 2 + bit]
            counts[a * 2 + bit] = counts[b * 2 + bit]
            counts[b * 2 + bit] = count
          }
          for state in 1..<256 {
            if transitions[state] == a {
              transitions[state] = b
            } else if transitions[state] == b {
              transitions[state] = a
            }
          }
        }
        changed = true
      }
    }
  }
}

///|
/// For one estimated bit probability, find the lowest-cost initial state for
/// each sample count by propagating the distribution through the state table.
fn best_initial_states(
  one_state : FixedArray[Int],
  costs : FixedArray[Double],
  probability : Int,
) -> FixedArray[Int] {
  let best = FixedArray::make(256, 128)
  let best_cost = FixedArray::make(256, 1.0e100)
  let chance = probability.to_double() / 256.0
  let bit_cost = FixedArray::makei(256, fn(i) {
    if i == 0 { 0.0 } else { chance * costs[i] + (1.0 - chance) * costs[256 - i] }
  })
  let mut current = FixedArray::make(256, 0.0)
  let mut next = FixedArray::make(256, 0.0)
  for initial in Int::max(1, probability - 10)..<Int::min(probability + 11, 256) {
    if one_state[initial] == 0 {
      continue
    }
    current.fill(0.0)
    current[initial] = 1.0
    let mut total = 0.0
    for count in 0..<256 {
      next.fill(0.0)
      for state in 1..<256 {
        let weight = current[state]
        if weight != 0.0 {
          total += weight * bit_cost[state]
          next[one_state[state]] += weight * chance
          next[256 - one_state[256 - state]] += weight * (1.0 - chance)
        }
      }
      if total < best_cost[count] {
        best_cost[count] = total
        best[count] = initial
      }
      let previous = current
      current = next
      next = previous
    }
  }
  best
}

///|
fn trained_state(
  probabilities : Array[FixedArray[Int]?],
  one_state : FixedArray[Int],
  costs : FixedArray[Double],
  zeros : Int64,
  ones : Int64,
  gops : Int,
) -> Int {
  let samples = zeros + ones
  if samples == 0L {
    return 128
  }
  let probability = Int::max(1, Int::min(255,
    (256.0 * ones.to_double() / samples.to_double() + 0.5).to_int(),
  ))
  let states = match probabilities[probability] {
    Some(states) => states
    None => {
      let states = best_initial_states(one_state, costs, probability)
      probabilities[probability] = Some(states)
      states
    }
  }
  states[Int64::min(255L, samples / gops.to_int64()).to_int()]
}

///|
fn Ffv1Encoder::load_pass_stats(self : Ffv1Encoder, stats : Ffv1PassStats) -> Unit raise {
  if stats.gops <= 0 || self.bits_per_raw_sample != stats.bits || self.ac != stats.coder {
    raise Ffv1EncInvalid("ffv1: incompatible first-pass statistics")
  }
  let costs = FixedArray::makei(256, fn(i) {
    if i == 0 { 0.0 } else { -@math.log2(i.to_double() / 256.0) }
  })
  let rc = @dec.RangeCoder::make()
  rc.build_rac_states(214748364, 256 - 8)
  let one_state = if self.ac == @dec.AC_RANGE_CUSTOM_TAB {
    optimize_transitions(self.state_transition, stats.transitions, costs)
    self.state_transition
  } else {
    rc.one_state
  }
  let probabilities : Array[FixedArray[Int]?] = Array::make(256, None)
  for index in 0..<self.quant_table_count {
    let initial = self.initial_states[index]
    let counts = stats.contexts[index]
    for bit in 0..<@dec.CONTEXT_SIZE {
      let mut zeros = 0L
      let mut ones = 0L
      let mut first = 0
      for context in 0..<initial.length() {
        let offset = (context * @dec.CONTEXT_SIZE + bit) * 2
        if context > 0 && counts[offset] + counts[offset + 1] > 200L ||
          zeros + ones > 200L {
          let state = trained_state(probabilities, one_state, costs, zeros, ones, stats.gops)
          for i in first..<context {
            initial[i][bit] = state
          }
          first = context
          zeros = 0L
          ones = 0L
        }
        zeros += counts[offset]
        ones += counts[offset + 1]
        initial[context][bit] = trained_state(probabilities, one_state, costs, zeros, ones, stats.gops)
      }
    }
  }
}

///|
fn Ffv1Encoder::write_initial_states(
  self : Ffv1Encoder,
  coder : @dec.RangeCoder,
  state : FixedArray[Int],
) -> Unit {
  let models = FixedArray::makei(@dec.CONTEXT_SIZE, fn(_) {
    FixedArray::make(@dec.CONTEXT_SIZE, 128)
  })
  for table in self.initial_states {
    let custom = table.any(fn(row) { row.any(fn(value) { value != 128 }) })
    coder.put_rac(state, 0, if custom { 1 } else { 0 })
    if custom {
      for context, row in table {
        for bit, value in row {
          let predictor = if context == 0 { 128 } else { table[context - 1][bit] }
          let delta = ((value - predictor + 128) & 255) - 128
          @dec.put_symbol(coder, models[bit], 0, delta, true)
        }
      }
    }
  }
}
