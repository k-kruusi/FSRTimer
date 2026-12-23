# FSRTimer

A small World of Warcraft: Forever addon for the five second rule. After you spend mana, your spirit-based mana regen stops for five seconds. FSRTimer shows those five seconds as a thin bar, like a swing timer: it starts empty and blue when a cast spends mana, fills from left to right with a spark at its edge and the seconds left on the right, and turns green when it is full, because your regen is back. Every cast that spends mana starts it over.

```
[=========>               5 sec rule   3.1]
[=========================  Regen         ]
```

Only casts that really spend mana count. A free Clearcasting or Inner Focus cast, a wand's Shoot, a rage or energy ability, a potion and Life Tap all leave the bar alone, and so does mana lost to an enemy's Mana Burn (unless it lands within half a second of one of your free casts). Channels count when they begin.

## Install

1. Copy the `FSRTimer` folder into `World of Warcraft\_forever_\Interface\AddOns\`, so you get an `AddOns\FSRTimer` folder. From a copy of this repository, `python tools/install.py` does that, and finds the Forever folder on Windows.
2. Fully close WoW and start it again. A brand-new addon is only picked up on a fresh start.
3. Check that FSRTimer is ticked in the AddOns list on the character screen.

## Use

Cast a spell that costs mana. The bar shows below the middle of the screen, runs for five seconds, flashes green and fades out. To move it, type `/fsr unlock`, drag it, then `/fsr lock`. A locked bar lets your clicks through to the world. `/fsr test` runs it once so you can see it.

Settings live in the game's own options: Esc, Options, AddOns, FSRTimer. To jump there, type `/fsr config`, or right-click FSRTimer in the minimap's addon list (left-click turns the bar on or off). Every setting also has a command:

| Command | What it does |
| --- | --- |
| `/fsr` | Help, with your current settings |
| `/fsr config` | Open the settings panel |
| `/fsr on`, `/fsr off` | Turn the bar on or off |
| `/fsr unlock`, `/fsr lock` | Drag the bar somewhere else, then lock it |
| `/fsr reset` | Put the bar back in its first spot |
| `/fsr idle` | Turn on or off keeping the bar shown between casts, full and green (`/fsr idle on` or `off` sets it) |
| `/fsr width 250` | Set the bar's width, from 80 to 400 pixels |
| `/fsr test` | Run the five seconds once |

## How it knows a cast spent mana

The game tells addons when one of your casts goes off and when your mana changes, but not which cast cost what. FSRTimer pairs the two: a cast and a drop in your mana within half a second of each other are one cast that spent mana. A spell the game's own cost table says costs no mana never counts. If Forever ever hides your mana from addons during a fight, the spell's cost decides on its own, so a free Clearcasting cast there would restart the bar.

## For developers

```
python -I tests/run_lua_tests.py                              # the addon itself in Lua 5.1 (pip install lupa)
python -I tests/check_api.py <wow-ui-source forever checkout>  # every API it uses exists in Forever
```

The API check reads Blizzard's UI source as mirrored at [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source/tree/forever) (branch `forever`).

## License

GPL-3.0, like its sibling addons [DropScout](https://github.com/k-kruusi/DropScout) and CCScout.

World of Warcraft and its names belong to Blizzard Entertainment.
