// Whether a session's tool calls are going round in circles.
//
// Three rules, all on the calls of one session since the person last typed: the same
// call three times in a row, the same edit twice in a row, and a short cycle, where the
// newest calls are only two or three different ones taking turns. Refusing alone doesn't
// always end a loop: in the pi-dev-skills bench a model went on for dozens of replies. So
// the third refusal within 40 calls ends the run.

const WINDOW = 12
const DISTINCT = 3
const STOP_AT = 3 // repeat refusals that end the run...
const STOP_WITHIN = 40 // ...when they fall within this many calls

export const newLoop = () => ({ calls: [], refusals: [], count: 0 })

// A call made once in the window has not repeated, so answering a refusal with
// something new lets that call, and the rerun after it, run.
function isShortCycle(calls) {
  if (calls.length < WINDOW) return false
  const counts = new Map()
  for (const sig of calls) counts.set(sig, (counts.get(sig) ?? 0) + 1)
  return counts.size <= DISTINCT && [...counts.values()].every((n) => n >= 2)
}

// Records a call. Returns why it is a loop, or null.
export function loopReason(loop, tool, args) {
  const sig = JSON.stringify({ tool, args })
  loop.count++
  loop.calls.push(sig)
  if (loop.calls.length > WINDOW) loop.calls.shift()
  const last = (n) => loop.calls.length >= n && loop.calls.slice(-n).every((s) => s === sig)
  if (tool === "edit" && last(2)) return "edit"
  if (last(3)) return "repeat"
  return isShortCycle(loop.calls) ? "cycle" : null
}

// Counts one repeat refusal. True when it is the one that ends the run.
export function endsRun(loop) {
  loop.refusals = loop.refusals.filter((at) => loop.count - at <= STOP_WITHIN)
  loop.refusals.push(loop.count)
  return loop.refusals.length === STOP_AT
}
