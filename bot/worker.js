// The Limbusintosh Discord bot: private tickets and Steam news, on a Cloudflare Worker.
const VIEW = 1n << 10n, SEND = 1n << 11n, EMBED = 1n << 14n, ATTACH = 1n << 15n, HISTORY = 1n << 16n
const MANAGE_CHANNELS = 1n << 4n
const MEMBER = String(VIEW | SEND | EMBED | ATTACH | HISTORY)
const NEWS = 'https://api.steampowered.com/ISteamNews/GetNewsForApp/v2/?appid=1973530&count=8&maxlength=1&feeds=steam_community_announcements'

async function discord(env, method, path, body) {
  const response = await fetch('https://discord.com/api/v10' + path, {
    method,
    headers: { authorization: 'Bot ' + env.BOT_TOKEN, 'content-type': 'application/json' },
    body: body && JSON.stringify(body),
  })
  if (!response.ok) throw new Error(`${method} ${path}: ${response.status} ${await response.text()}`)
  return response.status === 204 ? null : response.json()
}

const bytes = hex => Uint8Array.from(hex.match(/../g) ?? [], pair => parseInt(pair, 16))

async function fromDiscord(env, request, body) {
  const signature = request.headers.get('x-signature-ed25519')
  const time = request.headers.get('x-signature-timestamp')
  if (!signature || !time) return false
  const key = await crypto.subtle.importKey('raw', bytes(env.PUBLIC_KEY), { name: 'Ed25519' }, false, ['verify'])
  return crypto.subtle.verify('Ed25519', key, bytes(signature), new TextEncoder().encode(time + body))
}

export async function openTicket(env, user) {
  const channels = await discord(env, 'GET', `/guilds/${env.GUILD_ID}/channels`)
  const open = channels.find(c => c.parent_id === env.TICKET_CATEGORY && c.topic === `ticket:${user.id}`)
  if (open) return `You already have a ticket: <#${open.id}>`
  const name = user.username.toLowerCase().replace(/[^a-z0-9_-]/g, '') || user.id
  const channel = await discord(env, 'POST', `/guilds/${env.GUILD_ID}/channels`, {
    name: `ticket-${name}`,
    type: 0,
    parent_id: env.TICKET_CATEGORY,
    topic: `ticket:${user.id}`,
    // Hidden from everyone but the person who opened it (and admins).
    permission_overwrites: [
      { id: env.GUILD_ID, type: 0, deny: String(VIEW) },
      { id: user.id, type: 1, allow: MEMBER },
    ],
  })
  await discord(env, 'POST', `/channels/${channel.id}/messages`, {
    content: `<@${user.id}> only you and the admins can see this.\n\nPlease say:\n1. What you did and what happened\n2. Your macOS and Limbusintosh versions\n3. The launcher log, if you can (**… → Show Launcher Log**)\n\nDon't send passwords, tokens or game files.`,
    allowed_mentions: { users: [user.id] },
    components: [{ type: 1, components: [{ type: 2, style: 2, label: 'Close ticket', custom_id: 'close_ticket' }] }],
  })
  return `Your private ticket is ready: <#${channel.id}>`
}

// Closing hides the channel from its opener and keeps the history for the admins.
export async function closeTicket(env, channelID, member) {
  const channel = await discord(env, 'GET', `/channels/${channelID}`)
  const owner = channel.parent_id === env.TICKET_CATEGORY && channel.topic?.match(/^ticket:(\d+)$/)?.[1]
  if (!owner) return 'This ticket is already closed.'
  if (member.user.id !== owner && !(BigInt(member.permissions ?? 0) & MANAGE_CHANNELS)) {
    return 'Only the person who opened it or an admin can close it.'
  }
  await discord(env, 'PUT', `/channels/${channelID}/permissions/${owner}`, { type: 1, deny: String(VIEW) })
  await discord(env, 'PATCH', `/channels/${channelID}`, { name: channel.name.replace('ticket-', 'closed-'), topic: `closed:${owner}` })
  return 'Ticket closed.'
}

// Posts Steam announcements not yet in the channel. The channel itself is the record.
export async function postNews(env) {
  const response = await fetch(NEWS)
  if (!response.ok) throw new Error('Steam news: ' + response.status)
  const items = (await response.json()).appnews.newsitems
  const posted = await discord(env, 'GET', `/channels/${env.NEWS_CHANNEL}/messages?limit=50`)
  const seen = posted.map(m => m.content).join('\n')
  const newSince = Date.now() / 1000 - 3 * 86400
  for (const item of items.filter(i => i.date > newSince && !seen.includes(i.url)).reverse()) {
    await discord(env, 'POST', `/channels/${env.NEWS_CHANNEL}/messages`, {
      content: `**${item.title}**\n${item.url}`,
      allowed_mentions: { parse: [] },
    })
  }
}

export default {
  async fetch(request, env, ctx) {
    if (request.method !== 'POST') return new Response('Limbusintosh bot')
    const body = await request.text()
    if (!await fromDiscord(env, request, body)) return new Response('bad signature', { status: 401 })
    const event = JSON.parse(body)
    if (event.type === 1) return Response.json({ type: 1 })
    const action = event.type === 3 && event.guild_id === env.GUILD_ID && event.data.custom_id
    if (action !== 'open_ticket' && action !== 'close_ticket') return new Response('unknown', { status: 400 })
    // Answer at once, then do the work: Discord only waits three seconds.
    ctx.waitUntil((async () => {
      let content
      try {
        content = action === 'open_ticket'
          ? await openTicket(env, event.member.user)
          : await closeTicket(env, event.channel_id, event.member)
      } catch (error) {
        console.error(error)
        content = 'That did not work. Please tell an admin.'
      }
      await fetch(`https://discord.com/api/v10/webhooks/${event.application_id}/${event.token}/messages/@original`, {
        method: 'PATCH',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ content }),
      })
    })())
    return Response.json({ type: 5, data: { flags: 64 } })
  },
  async scheduled(event, env, ctx) {
    ctx.waitUntil(postNews(env))
  },
}
