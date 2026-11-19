// Joins N bots to a server and makes them act like one tier of player.
// Movement is plain key presses (no pathfinding) so one machine can run many bots.
//
// Usage: node wander.js [--host localhost] [--port 25565] [--count 20] [--tier 2]
//                       [--spread 32] [--center x,z] [--prefix bot] [--join-delay 300]
//                       [--duration seconds]   (default: run until stopped)
//                       [--shards N] [--first 1]
//   --tier    1: AFK, joins and stands still.
//             2: walks to random points within --spread blocks of the center, an area the
//                server has already loaded (default).
//             3: picks its own direction and keeps walking straight, always into new,
//                unexplored chunks.
//   --first   number of the first bot (bots are named <prefix><number>); swarm.js uses it
//             to give each process its own range of names.
//   --shards  static sharding behind Velocity: bot i asks for shard ((i-1) mod N)+1 by
//             joining via "shardK.cs452", like a player picking a fixed world.
//             Without it, ShardRouter places bots on the emptiest shard (dynamic).
//   --spread  how far from the center bots roam, in blocks (small = crowded hotspot)
//   --center  where they roam around; defaults to each bot's spawn point

const mineflayer = require('mineflayer')

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => {
    if (a.startsWith('--')) acc.push([a.slice(2), all[i + 1]])
    return acc
  }, [])
)
const HOST = args.host || 'localhost'
const PORT = Number(args.port || 25565)
const COUNT = Number(args.count || 20)
const SPREAD = Number(args.spread || 32)
const PREFIX = args.prefix || 'bot'
const JOIN_DELAY = Number(args['join-delay'] || 300)
const CENTER = args.center ? args.center.split(',').map(Number) : null
const SHARDS = Number(args.shards || 0)
const FIRST = Number(args.first || 1)
const TIER = Number(args.tier || 2)

let online = 0

function startBot (i) {
  const name = `${PREFIX}${String(i).padStart(3, '0')}`
  const opts = { host: HOST, port: PORT, username: name, auth: 'offline', version: '1.20.1' }
  if (SHARDS) opts.fakeHost = `shard${((i - 1) % SHARDS) + 1}.cs452`
  const bot = mineflayer.createBot(opts)
  let timer = null

  bot.once('spawn', () => {
    online++
    if (TIER === 1) return // AFK: stay where we spawned

    const [cx, cz] = CENTER || [bot.entity.position.x, bot.entity.position.z]
    const heading = Math.random() * 2 * Math.PI // tier 3: this bot's own direction
    const pickTarget = () => {
      if (TIER === 3) {
        bot.look(heading, 0, true) // always the same way, so always new land ahead
      } else {
        const target = { x: cx + (Math.random() * 2 - 1) * SPREAD, z: cz + (Math.random() * 2 - 1) * SPREAD }
        const p = bot.entity.position
        bot.look(Math.atan2(-(target.x - p.x), -(target.z - p.z)), 0, true)
      }
      bot.setControlState('forward', true)
    }
    pickTarget()
    // Every ~0.5 s: if the bot barely moved, it is blocked, so jump and sometimes turn.
    // Otherwise pick a new target now and then (every few seconds on average).
    let last = bot.entity.position.clone()
    timer = setInterval(() => {
      if (!bot.entity) return
      const moved = bot.entity.position.distanceTo(last)
      last = bot.entity.position.clone()
      const stuck = moved < 0.5
      bot.setControlState('jump', stuck)
      if ((stuck && Math.random() < 0.3) || Math.random() < 0.08) pickTarget()
    }, 400 + Math.random() * 200)
  })

  bot.on('kicked', (reason) => console.log(`${name} kicked: ${JSON.stringify(reason)}`))
  bot.on('error', (err) => console.log(`${name} error: ${err.message}`))
  bot.on('end', () => {
    clearInterval(timer)
    online = Math.max(0, online - 1)
  })
}

// One bot failing must not take down the others.
process.on('uncaughtException', (err) => console.log(`uncaught: ${err.message}`))

console.log(`Joining ${COUNT} tier-${TIER} bots to ${HOST}:${PORT}` + (TIER === 2 ? ` (spread ${SPREAD} blocks)` : ''))
for (let k = 1; k <= COUNT; k++) setTimeout(() => startBot(FIRST + k - 1), k * JOIN_DELAY)
setInterval(() => console.log(`${new Date().toLocaleTimeString()}  online: ${online}/${COUNT}`), 10000)
if (args.duration) setTimeout(() => process.exit(0), Number(args.duration) * 1000)
