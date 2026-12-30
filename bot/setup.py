import json, sys
sys.path.insert(0, '../build')
from dc import *
def check(r):
    if isinstance(r, dict) and 'error' in r: raise SystemExit(f"{r['error']} {r['detail']}")
    return r
chans = check(api('GET', f'/guilds/{GUILD}/channels'))
def ensure(name, kind=0, parent=None, topic=None, deny=0):
    for c in chans:
        if c['name'] == name and c['type'] == kind: return c, False
    body = {'name': name, 'type': kind, 'parent_id': parent, 'topic': topic}
    if deny: body['permission_overwrites'] = [{'id': GUILD, 'type': 0, 'deny': str(deny)}]
    c = check(api('POST', f'/guilds/{GUILD}/channels', body)); chans.append(c); return c, True
info, _ = ensure('Information', 4)
support, _ = ensure('Support', 4)
news, _ = ensure('limbus-news', 0, info['id'], 'Limbus Company announcements from Steam', (1<<11)|(1<<35)|(1<<36))
panel, new_panel = ensure('open-a-ticket', 0, support['id'], 'Report a bug privately', (1<<11)|(1<<35)|(1<<36))
tickets, _ = ensure('Tickets', 4, deny=1<<10)
if new_panel:
    check(api('POST', f"/channels/{panel['id']}/messages", {
        'content': '**Report a bug privately**\nPress the button to open a channel only you and the admins can see.',
        'components': [{'type': 1, 'components': [{'type': 2, 'style': 1, 'label': 'Open a ticket', 'custom_id': 'open_ticket'}]}]}))
welcome = next(c for c in chans if c['name'] == 'welcome')
invite = check(api('POST', f"/channels/{welcome['id']}/invites", {'max_age': 0, 'max_uses': 0, 'unique': False}))
app = check(api('GET', '/applications/@me'))
config = {'name': 'limbusintosh-bot', 'main': 'worker.js', 'compatibility_date': '2026-12-01',
          'triggers': {'crons': ['*/15 * * * *']}, 'observability': {'enabled': True},
          'vars': {'GUILD_ID': GUILD, 'PUBLIC_KEY': app['verify_key'], 'NEWS_CHANNEL': news['id'], 'TICKET_CATEGORY': tickets['id']}}
json.dump(config, open('wrangler.jsonc', 'w'), indent=2)
print('invite https://discord.gg/' + invite['code'])
