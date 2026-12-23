# Spell Circuit

A co-op roguelike ARPG for 1 to 4 players that runs in the browser. When two spells of different elements touch, they become something new, whoever cast them.

Play: https://mmmick.github.io/spell-circuit/

Six classes, 18 spells, 6 runes, 12 passives. The host picks one of two modes:
- **Dungeon**: three random floors of connected rooms with walls, pits and element pools. Fights lock the doors; each floor has a champion, a chest, a healing font and a boss.
- **Arena**: 12 waves in one hall, 2 bosses.

After every fight each player picks new spells, passives or upgrades. The code, models, icons, sound effects and music were made with AI.

## Controls
WASD move, mouse aim, LMB / RMB / Q / E cast, Space dash, Esc settings. Stand near a fallen ally to revive them. In the dungeon, stand in a doorway to leave: right away when everybody is there (2 seconds on stairs), otherwise after 6 seconds. If you already stood there when the fight ended, step out and back in. The host can switch modes with M in the lobby.

## Multiplayer
Press "Copy invite link" in the lobby. Players connect directly to each other (WebRTC, found through public Nostr relays); there is no game server. Players in a room can therefore see each other's IP address. Some networks block direct connections. The host must keep their tab visible, and the run ends if the host leaves. Only play with people you trust.

## Development
Needs Godot 4.8 with its web export templates, and Node 22 or newer. Set `GODOT` if `godot` is not on PATH.

```
npm ci
npm test           # game rules, headless
npm run build      # web export to dist/
npm run serve      # http://localhost:8060
npm run webtest    # drives real Chrome windows
```

Add `?test=1` to the address to allow the F2 load test. Models: `tools/models/build.py` (Blender 4.2). Audio: `tools/audio/build.py` (Python, numpy, ffmpeg). Icons: `tools/icons.py`. Design notes: PLAN.md and CONTRACT.md.
