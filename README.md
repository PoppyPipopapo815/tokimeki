<div align="center">

<img src="assets/emblem.png" alt="TokiMeki Loader logo" width="220">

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

## <img src="assets/emblem.png" alt="" width="32" align="top"> Features

Everything is in one window with nine tabs.

### Home

Your profile, the game and server you're in, and live ping and FPS.

### Protect

| Feature | What it does |
| --- | --- |
| **Shield** | Blocks kill parts, the void and ragdoll |
| **Anti-fling** | Stops other players from pushing or spinning you |
| **Anti-AFK** | Makes a small hop every 4 minutes while you're away, so you aren't kicked for idling |
| **Unstick** | Frees you when you're stuck |
| **Anti-teleport** | Stops others from taking or moving you. Your own seats and teleports still work |
| **Anti-trap** | Frees you when someone grabs you |
| **Anti-spam** | Softens loud sounds and hides big effects |
| **Auto rejoin** | Brings you back after a disconnect |

### Character

| Feature | What it does |
| --- | --- |
| **Walk** | Walk slowly instead of running, with a key you can change |
| **Walk speed and jump power** | Set your own numbers, or leave them blank for the game's default |
| **Fly** | Fly at the speed you choose, and stay in the air when you stop |
| **Free cam** | Move the camera around without your character |
| **Quick reset** | Respawn right where you're standing |
| **Checkpoint** | Save a spot and respawn there after dying |
| **Teleport tool** | Hold it and double-click a spot to go there |

### Players

Search for a player and tap their name to open their profile. From there you can teleport to them, view them, sit on their head, ride on their back, stand beside them or copy their avatar. Tap **STOP COPY** to get your own look back. Only you see the copied avatar.

### Emotes

541 emotes with search and favorites. Point at one to see it move. Five speeds, from reverse to hyper, each with its own key.

### Animation

76 styles for walk, run, fall, jump, swim, climb and idle: Roblox's own, old and new, plus popular ones made by players. Use a full set or mix them. Other players see them too. Needs an R15 avatar. Type a name in the search bar to find one fast.

### Shaders

| Feature | What it does |
| --- | --- |
| **Skies** | Sunset, Golden, Cherry, Lavender and Aurora, with drifting clouds and stars |
| **Color grade** | Color wheels for lift, gamma, gain and offset, plus contrast, saturation and temperature |
| **Hold compare** | Hold it to see the game without your changes |

Only you see the shaders.

### Misc

| Feature | What it does |
| --- | --- |
| **Window size** | Small, normal or big. The window also fits your screen by itself |
| **Loader color** | Pink, red, orange, green, teal, blue, purple or mono. The logo changes too |
| **Sky floor** | Places a floor under your feet, anywhere |
| **FPS saver** | Fewer effects for a smoother game |
| **Light effects** | A simpler sky and shaders for slow devices. Turns on by itself when your FPS stays low |
| **Clear weather** | Takes rain and snow away, mutes the rain sound and brings back bright, sunny light, on your screen only. Also gives more FPS |
| **Server hop and rejoin** | Pick another server from a list, or rejoin the one you're in |

### About

The loader's version and who made it.

## Controls

| Input | Action |
| --- | --- |
| `Right Shift` | Open or close the window |
| `−` button | Shrink the window to a draggable icon. Everything keeps running |
| `X` button | Close the script completely, protection included |
| `Left Ctrl` | Walk instead of run while **Character → Walk** is on: tap to switch, or hold |
| `Q` `E` `R` `F` `Y` | Emote speed: reverse, slow-mo, normal, fast, hyper |

Emote keys can be changed in **Emotes → Edit**, the walk key in **Character → Walk key**. If you choose `Left Shift` for it, a tap is Shift Lock and holding it walks.

## Requirements

- An executor that supports `HttpGet` and `loadstring`. Seen working in Solara and Xeno.
- To see the pictures and keep your settings, it also needs file support (`writefile` and `getcustomasset`).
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
