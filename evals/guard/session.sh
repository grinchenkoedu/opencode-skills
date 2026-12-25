#!/usr/bin/env bash
# What the guard (lib/dev-guard.js) keeps about one session: its loops, its missed
# edits, and the failing test runs of a /dev-implement step.
#
#   bash evals/guard/session.sh
#
# The plugin is loaded and its hooks are called the way OpenCode calls them. Needs node.
# Exits 0 when every case holds, 1 otherwise, naming each that does not.

set -u

root="$(cd "$(dirname "$0")/../.." && pwd)"
command -v node >/dev/null 2>&1 || { printf 'session: node is required to run the plugin — not installed\n' >&2; exit 1; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT INT TERM

cat > "$work/run.mjs" <<'JS'
import { writeFileSync } from "node:fs"
const [root, dir] = process.argv.slice(2)
const { DevGuard } = await import(`${root}/lib/dev-guard.js`)
let fails = 0
const fail = (m) => { fails++; console.log(`FAIL  ${m}`) }

// One plugin instance: OpenCode keeps one for the project, whatever the number of sessions.
async function guard() {
  const aborted = []
  const toasts = []
  const client = {
    session: { abort: async (o) => { aborted.push(o.path.id) } },
    tui: { showToast: async (o) => { toasts.push(o.body.message) } },
  }
  const hooks = await DevGuard({ directory: dir, client })
  // "" when the call may run, else the refusal
  const call = async (tool, args, sessionID = "s1") => {
    try { await hooks["tool.execute.before"]({ tool, sessionID, callID: "c" }, { args: { ...args } }); return "" }
    catch (e) { return e.message }
  }
  const after = async (output, sessionID = "s1", tool = "bash", args = { command: "npm test" }) => {
    const out = { title: "", output, metadata: {} }
    await hooks["tool.execute.after"]({ tool, sessionID, callID: "c", args }, out)
    return out.output
  }
  return {
    aborted, toasts, call, after,
    typed: (sessionID = "s1") => hooks["chat.message"]?.({ sessionID }, { message: {}, parts: [] }),
    command: (command, sessionID = "s1") => hooks["command.execute.before"]?.({ command, sessionID, arguments: "" }, { parts: [] }),
    request: async (messages) => { await hooks["experimental.chat.messages.transform"]?.({}, { messages }); return messages },
  }
}
const sh = (command) => ["bash", { command }]
const file = `${dir}/a.ts`
writeFileSync(file, "one\n  two\nthree\n")

// --- loops ---------------------------------------------------------------
// Two or three calls taking turns: the twelfth call is refused, and says to stop and report.
for (const cycle of [[sh("npm test"), sh("cat a.ts")], [sh("npm test"), sh("cat a.ts"), ["read", { filePath: file }]]]) {
  const g = await guard()
  const got = []
  for (let i = 0; i < 12; i++) got.push(await g.call(...cycle[i % cycle.length]))
  if (got.slice(0, 11).some(Boolean)) fail(`a loop of ${cycle.length} calls was refused before the twelfth: ${got.find(Boolean)}`)
  if (!got[11].includes("what blocks you")) fail(`a loop of ${cycle.length} calls was not refused on the twelfth: ${got[11]}`)
  if (await g.call(...sh("git status"))) fail("something new after the refusal was refused too")
}
// Work is not a loop: every edit differs, with the same test after each.
{
  const g = await guard()
  for (let i = 0; i < 12; i++) {
    const r = (await g.call("edit", { filePath: file, oldString: "one", newString: `one ${i}` })) || (await g.call(...sh("npm test")))
    if (r) { fail(`an edit and test cycle was refused: ${r}`); break }
  }
}
// The same write, a test, a read: the write is refused for changing nothing, and still counts.
{
  const g = await guard()
  let last = ""
  for (let i = 0; i < 12; i++) last = await g.call(...[["write", { filePath: file, content: "one\n  two\nthree\n" }], sh("npm test"), ["read", { filePath: file }]][i % 3])
  if (!last.includes("what blocks you")) fail(`a loop around a write that changes nothing was not caught: ${last}`)
}
// So does a directory read as a file, refused every time.
{
  const g = await guard()
  let last = ""
  for (let i = 0; i < 3; i++) last = await g.call("read", { filePath: dir })
  if (!last.includes("what blocks you")) fail(`repeated reads of a directory were not caught as a loop: ${last}`)
}
// The third repeat refusal ends the run, once, and says so to the person.
{
  const g = await guard()
  for (let i = 0; i < 4; i++) await g.call(...sh("npm test"))
  await new Promise((r) => setTimeout(r, 5))
  if (g.aborted.length) fail("two repeat refusals already ended the run")
  const r = await g.call(...sh("npm test"))
  await new Promise((r) => setTimeout(r, 5))
  if (g.aborted.join() !== "s1") fail(`the third repeat refusal did not end the run once: ${g.aborted.join() || "not at all"}`)
  if (!r.includes("dev-guard refuses")) fail(`the call that ended the run was not refused: ${r}`)
  if (!g.toasts.join().includes("loop")) fail("ending the run did not tell the person why")
}
// Far apart, they are not one loop.
{
  const g = await guard()
  for (let k = 0; k < 3; k++) {
    for (let i = 0; i < 3; i++) await g.call(...sh("npm test"))
    for (let i = 0; i < 25; i++) await g.call(...sh(`cat ${k}-${i}`))
  }
  await new Promise((r) => setTimeout(r, 5))
  if (g.aborted.length) fail("three repeats spread over 80 calls ended the run")
}
// Another session's calls do not count, and what the person types starts afresh.
{
  const g = await guard()
  const got = [await g.call(...sh("npm test")), await g.call(...sh("npm test"), "s2"), await g.call(...sh("npm test")), await g.call(...sh("npm test"), "s2")]
  if (got.some(Boolean)) fail("two sessions running the same command counted as one loop")
  await g.typed()
  if (await g.call(...sh("npm test"))) fail("a new message from the person did not clear the count")
}
// Without a client, as in the other suites, a loop is still refused.
{
  const hooks = await DevGuard({ directory: dir })
  let refused = 0
  for (let i = 0; i < 6; i++) try { await hooks["tool.execute.before"]({ tool: "bash" }, { args: { command: "ls" } }) } catch (e) { if (e.message.startsWith("dev-guard refuses")) refused++ }
  if (refused !== 4) fail(`without a client ${refused} of 4 repeats were refused`)
}

// --- a missed edit -------------------------------------------------------
// OpenCode calls no after-hook for a tool that failed, so the hint goes into the request.
const error = "Could not find oldString in the file. It must match exactly, including whitespace, indentation, and line endings."
const miss = (callID, state = {}, tool = "edit") => ({
  info: { role: "assistant", id: `m-${callID}` },
  parts: [{ type: "tool", tool, callID, state: { status: "error", input: { filePath: file, oldString: "one\n  TWO", newString: "x" }, error, ...state } }],
})
const user = { info: { role: "user", id: "u" }, parts: [{ type: "text", text: "hi" }] }
const errorOf = (m) => m.parts[0].state.error
{
  const g = await guard()
  const [, m] = await g.request([user, miss("c1")])
  const first = errorOf(m)
  if (!first.startsWith(error) || !first.includes("line 2 is `  two`")) fail(`a missed edit has no hint: ${first}`)
  // The next request is built from the stored messages again: the same words, whatever the file says now.
  writeFileSync(file, "changed\n")
  const again = await g.request([user, miss("c1"), miss("c2", { status: "completed", error: undefined, output: "ok" })])
  if (errorOf(again[1]) !== first) fail(`the hint changed in a later request: ${errorOf(again[1])}`)
  writeFileSync(file, "one\n  two\nthree\n")
}
{
  // An old miss was about the file as it was then.
  const g = await guard()
  const [m] = await g.request([miss("old"), user])
  if (errorOf(m) !== error) fail("a miss from before this run got a hint from the file as it is now")
  for (const [what, x] of [["another tool", miss("c3", {}, "bash")], ["another error", miss("c4", { error: "Permission denied" })], ["odd arguments", miss("c5", { input: null })]]) {
    const before = errorOf(x)
    const [r] = await g.request([x])
    if (errorOf(r) !== before) fail(`${what} got a missed-edit hint`)
  }
}

// --- failing test runs ---------------------------------------------------
const red = "✗ x\n\n Test Files  1 failed (1)\n      Tests  2 failed | 5 passed (7)"
const runs = async (g, n, text = red, s = "s1") => { let out = ""; for (let i = 0; i < n; i++) out = await g.after(text, s); return out }
const offers = (t) => t.includes("test-open.sh")
{
  const g = await guard()
  await g.command("dev-implement"); await g.typed()
  if (offers(await runs(g, 4))) fail("test-open.sh was offered before the fifth failing run")
  const fifth = await runs(g, 1)
  if (!offers(fifth) || !fifth.startsWith(red)) fail(`the fifth failing run did not offer test-open.sh: ${fifth}`)
  if (!fifth.includes(`${root}/lib/test-open.sh`)) fail("the offer does not name the script by its path")
  if (offers(await runs(g, 5))) fail("the offer was made twice in one step")
  await g.command("dev-implement")
  if (!offers(await runs(g, 5))) fail("the next step gets no offer")
  await g.command("dev-review")
  if (offers(await runs(g, 6))) fail("another command got the offer")
}
{
  const g = await guard()
  if (offers(await runs(g, 6))) fail("a session with no /dev-implement got the offer")
  // The model can load the skill itself.
  await g.after("skill text", "s3", "skill", { name: "dev-implement" })
  if (!offers(await runs(g, 5, red, "s3"))) fail("a step started through the skill tool gets no offer")
  await g.command("dev-implement", "s4")
  for (const [what, text] of [["a pass", "Tests  7 passed (7)"], ["a red run", `RED PROVEN\n${red}`], ["an open test", `TEST OPEN\n${red}`], ["a file that never loaded", "SyntaxError: x\nℹ fail 1"]])
    if (offers(await runs(g, 6, text, "s4"))) fail(`${what} counted as a failing run`)
  for (const [runner, text] of [["PHPUnit", "Tests: 4, Assertions: 9, Failures: 1."], ["pytest", "== 1 failed, 3 passed in 0.1s =="], ["go", "--- FAIL: TestX (0.00s)"], ["node", "ℹ pass 3\nℹ fail 1"], ["a grep of vitest", " FAIL  a.test.ts > adds"]]) {
    await g.command("dev-implement", "s5")
    if (!offers(await runs(g, 5, text, "s5"))) fail(`a failing ${runner} run was not counted`)
  }
}
if (!fails) console.log("session: loops, missed edits and failing runs behave")
process.exit(fails ? 1 : 0)
JS

node "$work/run.mjs" "$root" "$work"
