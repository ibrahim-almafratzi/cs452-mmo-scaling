// Runs many bots by splitting them over several wander.js processes. One Node process uses
// a single core for its main loop, and when that core saturates, bots fall behind and time
// out, which looks like server lag but is not. On our CloudLab nodes that took ~150-200
// standing bots; 50 walking bots already kept one process 80-95% busy on a 2.1 GHz VM core.
// So: --per-process bots each, and check the busiest process (tools/monitor.py).
//
// Usage: node swarm.js --count 600 [--per-process 50] [--join-delay 500] [wander.js options]
//   --join-delay is the gap between joins across the whole swarm (so the ramp rate stays
//   the same however many processes there are).

const { fork } = require('child_process')
const path = require('path')

const argv = process.argv.slice(2)
const get = (k, d) => { const i = argv.indexOf(`--${k}`); return i >= 0 ? argv[i + 1] : d }
const drop = (list, keys) => list.filter((a, i) =>
  !keys.some(k => a === `--${k}` || list[i - 1] === `--${k}`))

const COUNT = Number(get('count', 100))
const PER = Number(get('per-process', 50))
const DELAY = Number(get('join-delay', 300))
const passThrough = drop(argv, ['count', 'per-process', 'join-delay', 'first'])
const procs = Math.ceil(COUNT / PER)

console.log(`swarm: ${COUNT} bots in ${procs} processes, one join every ${DELAY} ms overall`)
const children = []
for (let p = 0; p < procs; p++) {
  const n = Math.min(PER, COUNT - p * PER)
  // Process p starts p*DELAY later and each process joins every procs*DELAY, so joins
  // interleave: bot 1 from process 0, bot 2 from process 1, ... at one per DELAY.
  setTimeout(() => {
    children.push(fork(path.join(__dirname, 'wander.js'), [
      ...passThrough, '--count', String(n), '--first', String(p * PER + 1),
      '--join-delay', String(procs * DELAY)
    ]))
  }, p * DELAY)
}
const stop = () => { children.forEach(c => c.kill()); process.exit(0) }
process.on('SIGINT', stop)
process.on('SIGTERM', stop)
