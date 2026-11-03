# Jump animation

The character now uses the downloaded `Jumping Up.fbx`, retargeted onto the existing warrior skeleton. Press Space in the game, or open `scenes/previews/character_preview.tscn` and press F6 to inspect **Jump_Up**.

The download contains an initial crouch followed by takeoff, ending in a tucked airborne pose. It does not contain a landing. The gameplay **Jump_Up** clip uses source frames 16–25 (0.30 seconds), skipping the crouch so the existing immediate jump input remains responsive. It holds its final pose during descent and blends back into idle or movement when grounded. Attacks still take priority over the airborne pose.

Root translation and rotation are removed from the gameplay clip. The source turns the whole rig roughly 36–41 degrees sideways and adds a tilt; the gameplay root instead retains the skeleton's rest orientation so aiming controls facing throughout the jump. Jump height, collision, movement, and multiplayer prediction continue to use the existing CharacterBody physics; animation does not add extra vertical movement. On entering the animation, velocity selects the current flight phase so remote characters and characters finishing an airborne attack do not replay takeoff late.

The gameplay pose also softens the source's deep upper-body curl and adjusts the neck to keep the head looking ahead with a slight natural downward angle. The complete unadjusted 0.833-second take is available as **Jump_Up_Source** for reference. Raw FBX and sampled transforms are preserved in `assets/animations/source/jumping_up.fbx` and `jumping_up.json`, excluded from export by that folder's `.gdignore`.

To rebuild, run Blender in background with `tools/animations/sample_sword_source.py -- jumping_up.fbx`, then Godot with `--headless --path . --script res://tools/animations/build_sword_library.gd -- --jumping`. The jump bake preserves existing sword, cast, and pack clips. A later sword rebuild also preserves the jump clips.

Basic checks: `tests/sword_animation.gd` validates the jump's root and foot bounds alongside the existing sword rig checks; `tests/jump_behavior.gd` exercises jump input, landing, and animation selection; `tests/run_network_tests.py --jump --impaired` checks predicted and replicated jumping.
