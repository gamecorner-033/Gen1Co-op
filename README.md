# Local Co-Op Mod for Pokemon Gen 1 PC port

> **⚠️ EARLY WORK IN PROGRESS — USE AT YOUR OWN RISK**  
> This project is in an early, highly experimental state. It is not in a final stable form, features may be incomplete, and **it may break your game or saves**. 

A custom modification that brings local 2-player co-op and a Pokémon Stadium-style hotkey battle system to the Pokeport engine. Play through the overworld and battle your friends locally using split keyboard controls!

---

## 🤖 Disclaimer: Made with Vibe Coding
This entire codebase and its architecture were built using **vibe coding**—relying heavily on AI collaboration, intuition, and iterative prompting rather than traditional, rigidly planned software engineering. Expect quirky edge cases, unconventional implementations, and plenty of room for community polish!

---

## ✨ Features

* **Start Menu Toggle:** Easily enable or disable co-op on the fly straight from the game's start menu (`CO-OP`).
* **Smart Clearance Spawning:** Player 2 spawns cleanly behind Player 1 only after Player 1 vacates a tile, preventing map-transition clipping and wall-glitching.
* **Independent Input Routing:** 
  * **Player 1:** Uses WASD for movement and standard interaction.
  * **Player 2:** Uses the Directional Arrow keys for independent movement.
* **Stadium-Style PvP Battles:** Rips out traditional scrolling menus during local PvP matches. Both players select their moves simultaneously using dedicated hotkeys (WASD for P1, Arrow Keys for P2) for fast-paced local battles.
* **Auto-Progressing Text:** Streamlined dialogue progression for smooth co-op flow.

## 📦 Installation

1. Ensure you have the base Pokeport engine set up and running via [LÖVE2D](https://love2d.org/).
2. Place this mod folder into your engine's `mods/` directory (e.g., `mods/coop/`).
3. Boot up the game, open the start menu, and select **CO-OP** to drop Player 2 into the world!

## 🎮 Controls

### Overworld
* **Player 1:** `W A S D` (Movement), `Z` / `Return` (Interact)
* **Player 2:** `Arrow Keys` (Movement)

### Battles (Stadium Mode)
* **Player 1:** `W` (Move 1), `S` (Move 2), `A` (Move 3), `D` (Move 4)
* **Player 2:** `UP` (Move 1), `DN` (Move 2), `LT` (Move 3), `RT` (Move 4)

## 🤝 Contributing

Since this is an experimental project built on vibes and AI assistance, **contributions, bug fixes, and cleanups are heavily encouraged!** Whether it's squashing bugs or building out missing features (like trade menus), feel free to jump in.

1. Fork the Project
2. Create your Feature Branch (`git checkout -b feature/AmazingFeature`)
3. Commit your Changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the Branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

## 📜 License

Distributed under the MIT License. See `LICENSE` for more information.
