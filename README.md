<div align="center">

<img src="assets/emblem.png" alt="TokiMeki Loader emblem" width="150">

# TokiMeki Loader

A Roblox hangout script with a Persona-style interface: protection, movement, emotes and screen filters in one window.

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
| **Protect** | Shield against kill parts, the void and ragdoll, plus anti-fling and anti-AFK |
| **Character** | Fly, walk speed, jump power, respawn checkpoint and a double-click teleport tool |
| **Players** | Player profiles with view, teleport, ride and copy avatar |
| **Emotes** | 541 emotes with search, favorites and speed keys you can change |
| **Shaders** | Seven soft presets, three slots for your own filters, and sliders for color, light, glow and more, only on your screen |
| **Misc** | Loader colors, sky floor, free cam, time of day, FPS saver and server hop |

## Controls

| Input | Action |
| --- | --- |
| `Right Shift` | Open or close the window |
| `−` button | Shrink the window to a draggable icon |
| `Q` `E` `R` `F` `Y` | Emote speed: reverse, slow-mo, normal, fast, hyper |

Emote keys can be changed in **Emotes → Edit**.

## Requirements

- An executor that supports `HttpGet` and `loadstring`.
- `getcustomasset`, `readfile` and `writefile` for the artwork and saved settings.

Your settings are saved on your own PC, in the executor's `workspace/cherryloader` folder.

## Good to know

- The shield can't stop a kill that the game's server forces on you.
- Using an executor is against Roblox's rules and can get an account banned. Use it at your own risk.

This is an unofficial fan project. It isn't affiliated with Roblox or with the owners of the characters and styles that inspired its design.

---

<div align="center">Made by <a href="https://mochiii-portfolio.vercel.app">Mochiii</a></div>
