# godot-pixel-core

The systems that isometric pixel-art games built with it share. The shipped addon is `addons/godot-pixel-core/`, its architecture is in the README there, and the OpenSpec context is in `openspec/config.yaml`.

## What goes in here, and what stays in the game

- **Here**: the systems any game can use, such as lighting, rendering, pathfinding, AI and menus. More than one game uses this, so nothing in the addon may assume a particular game's sprites, floor, scenes or settings. What differs between games is a setting on the node.
- **In the game**: its own sprites, levels, design and settings.

## How a change gets here

1. The ticket may live in the game's repo. The change itself is built here, on a branch.
2. Prove it with this repo's own test scenes and probes, not only in the game.
3. When the ticket is archived, the branch is merged into `main`. The Publish addon workflow then updates `addon-dist`.
4. The game's submodule, which follows `addon-dist`, moves to the new version in the same go.

Never commit to `addon-dist` by hand, and never edit the addon inside a game's submodule folder.
