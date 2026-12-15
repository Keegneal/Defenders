# Dependencies

- Godot runtime/editor used for verification: 4.6.3 stable, Windows x86_64. Standard editor/export templates; no custom GodotSteam editor.
- GodotSteam GDExtension: 4.23.2 for Godot 4.4+, Steamworks SDK 1.65, official distribution. Includes SteamMultiplayerPeer. Installed unchanged under `addons/godotsteam`; its license and readme are included there.
  - Source: https://codeberg.org/godotsteam/godotsteam
  - Archive: https://codeberg.org/godotsteam/godotsteam/releases/download/v4.23.2-gde/godotsteam-4.23.2-gdextension-plugin-4.4.zip
  - Asset listing: https://godotengine.org/asset-library/asset/2445
- Character: Quaternius RPG Character Pack, November 2020, `glTF/Warrior.gltf`, copied from the user's downloaded pack without changing the original. Embedded textures and 13 animation clips. CC0 license copied to `assets/characters/QUATERNIUS-LICENSE.txt`.
  - Source: https://quaternius.com/packs/rpgcharacters.html
- Imp and Puglin come from the Quaternius Bestiary – Dungeon Monsters Kit. The original meshes, textures and Quaternius Asset License are in assets/characters/bestiary/. Defenders generates their animation tracks in scripts/arena/monster_motion.gd.
- Enemy: Overaction Game Studio, Animated Low Poly Skeleton Pack 1.0 (`skeleton.fbx` with `LPolyPallete.png`), copied unchanged from the user's downloaded `Animated-Lowpoly-Skeleton-v1.0.zip` into `assets/characters/skeleton/`. Includes the clips attack, idle, pose, run, spawn and taunt. CC0 license copied to `assets/characters/skeleton/OVERACTION-LICENSE.txt` (crediting is optional).
  - Source: https://overactiongamestudio.com/
- Additional sword animation: user's downloaded `One Hand Sword Combo.fbx`, animation action `CharacterArmature|mixamo.com|Layer0`. Original preserved under `assets/animations/source/` with an import ignore marker. This additional Mixamo source is separate from the pack's CC0 assets. The animation was baked onto the existing 32-bone warrior, with planar root motion removed; a full take and two combat excerpts are saved in `assets/animations/player_animations.tres`. The build tools are in `tools/animations/`.

Only Windows x86_64 was exercised during implementation. Other extension binaries in the official package were not tested.

Official archive SHA-256: `4f1db786924ad0e1de9b161d87276b1a0b7504332ceec2e9c6694be202c33da4`.

- Terrain3D GDExtension/editor addon: **1.0.2-stable**, official TokisanGames release, MIT license. Installed under `addons/terrain_3d` with the bundled license; compatible with this Godot 4.6.3 project. Starter terrain textures are generated flat colors.
  - Source/release: https://github.com/TokisanGames/Terrain3D/releases/tag/v1.0.2-stable
  - Archive SHA-256: `a071850250ec5e596aa54da61c01d75768774eb379ee997584d426a45f4884a2`.
