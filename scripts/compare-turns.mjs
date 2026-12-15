// Run NexQ's actual pure turn decision function. Requires Node >= 24.
// Use only a pinned, verified upstream file. No model, credentials or user data.
import { readFileSync } from "node:fs"
import { createHash } from "node:crypto"
import { stripTypeScriptTypes } from "node:module"
import { runInNewContext } from "node:vm"
import assert from "node:assert/strict"

const version = "c756e9f796adffd3b4f5154049877b80e618836a"
const source = readFileSync(process.argv[2] ?? ".work/nexq/autoAnswer.ts","utf8")
assert.equal(createHash("sha256").update(source).digest("hex"),
    "7288cba863cb6d13326a5f492ca26bae3e227772e0e0cad59cbd4565d0532783")
const start = source.indexOf("export function sameQuestion(")
const end = source.indexOf("export function answerRunning(")
assert(start > 0 && end > start)
const js = stripTypeScriptTypes(source.slice(start,end).replaceAll("export ",""))
const decide = runInNewContext(js+"\ndecideTurnStep",{}, { timeout:1000 })
const outcomes = {}
function step(...input) {
    const result = decide(...input)
    outcomes[result.kind] = (outcomes[result.kind] ?? 0)+1
    if (result.replaces) outcomes.replaces = (outcomes.replaces ?? 0)+1
    return result
}
for (let i=0;i<90;i++) {
    const segmentId = String(i)
    const draft = "What did you build?"
    const complete = "What did you build and what did the team ship?"
    const early = { segmentId, question:draft, early:true }
    assert.equal(step("eager_end",segmentId,draft,null).kind,"answer")
    assert.equal(step("resumed",segmentId,null,early).kind,"withdraw")
    assert.equal(step("eager_end",segmentId,draft,null).kind,"answer")
    assert.equal(step("end",segmentId,complete,early).replaces,true)
    const final = {segmentId, question:complete,early:false}
    assert.equal(step("end",segmentId,complete.toUpperCase().slice(0,-1),final).kind,"none")
}
console.log(JSON.stringify({version,cycles:90,outcomes}))
