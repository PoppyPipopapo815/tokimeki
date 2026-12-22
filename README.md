<div align="center">

<img src="assets/emblem.png" alt="TokiMeki Loader emblem" width="150">

# TokiMeki Loader

A Roblox hangout script with a Persona-style interface: protection, movement, emotes, animations and moving skies in one window.

![Version](https://img.shields.io/badge/version-1.5-CC4A8B?style=flat-square)
![Language](https://img.shields.io/badge/Luau-0C0A0C?style=flat-square)
![Emotes](https://img.shields.io/badge/emotes-541-FF8CC3?style=flat-square)

</div>

## Quick start

Paste this into your executor and press **Execute**:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/PoppyPipopapo815/tokimeki/main/tokimeki.lua"))()
```

The first run downloads the images and the emote list, so it takes a little longer. Running the same line later always gives you the newest version.

## Features

| Tab | What it does |
| --- | --- |
| **Protect** | Shield against kill parts, the void and ragdoll, anti-fling and anti-AFK. Extra switches for anti-teleport, anti-trap, anti-spam and auto rejoin |
| **Character** | Slow walk, fly, walk speed, jump power, respawn checkpoint and a double-click teleport tool |
| **Players** | Player profiles with view, teleport, ride and copy avatar |
| **Emotes** | 541 emotes with search, favorites and speed keys you can change |
| **Animation** | 20 animation styles for walk, run, fall, jump, swim, climb and idle. Mix them freely; other players see them too (R15 only) |
| **Shaders** | Five moving skies (Sunset, Golden, Cherry, Lavender, Aurora) and color wheels for grading, only on your screen |
| **Misc** | Window size (it fits your screen by itself, phones included), eight loader colors that also recolor the logo, sky floor, free cam, FPS saver and server hop |

## Controls

| Input | Action |
| --- | --- |
| `Right Shift` | Open or close the window |
| `−` button | Shrink the window to a draggable icon. Everything keeps running |
| `X` button | Close the script completely, protection included |
| `Left Shift` | Walk instead of run while **Character → Walk** is on: tap to switch, or hold |
| `Q` `E` `R` `F` `Y` | Emote speed: reverse, slow-mo, normal, fast, hyper |

Emote keys can be changed in **Emotes → Edit**, the walk key in **Character → Walk key**. Shift Lock also uses `Left Shift`, so change the walk key if you use both.

## Requirements

- An executor that supports `HttpGet` and `loadstring`.
- `getcustomasset`, `readfile` and `writefile` for the artwork and saved settings.

Your settings, including the switches you left on, are saved on your own PC, in the executor's `workspace/cherryloader` folder.

## Good to know

- A sky downloads its pictures the first time you pick it, so give it a few seconds.
- The shield can't stop a kill that the game's server forces on you.
- Using an executor is against Roblox's rules and can get an account banned. Use it at your own risk.

## Credits

- The stars behind the Aurora sky come from the [Milky Way panorama](https://www.eso.org/public/images/eso0932a/) by ESO/S. Brunier, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), recolored and blended.

This is an unofficial fan project. It isn't affiliated with Roblox or with the owners of the characters and styles that inspired its design.

---

<div align="center">Made by <a href="https://mochiii-portfolio.vercel.app">Mochiii</a></div>
