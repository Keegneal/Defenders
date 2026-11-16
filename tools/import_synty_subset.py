"""Copy chosen POLYGON Fantasy Kingdom prefabs (Godot 4.5 package) into the project with every
mesh, material, texture and collision shape they depend on.

Paths are moved from res://Assets/PolygonFantasyKingdom/ to res://assets/synty/fantasy_kingdom/
so they don't collide with the project's lowercase assets/ folder on case-insensitive systems.
Text resources are rewritten; binary meshes that embed a path get the same-length prefix swapped in place.

Usage: python tools/import_synty_subset.py <path to POLYGON_Fantasy_Kingdom_Godot_*.zip> [Name ...]
Names are prefab names, or pack-relative file paths such as Textures/Ground/X.png.
With no names, the default look-test set below is copied. Re-running is safe.
"""
import re
import sys
import zipfile
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]
PREFIX = 'polygon-fantasy-kingdom/'
OLD = 'res://Assets/PolygonFantasyKingdom/'
NEW = 'res://assets/synty/fantasy_kingdom/'
DEFAULT = [
    # Buildings
    'SM_Bld_Preset_Church_01_A_Optimized', 'SM_Bld_Preset_Tower_01_Optimized', 'SM_Bld_Preset_House_Windmill_01_Optimized',
    'SM_Bld_Preset_Tavern_01_Optimized', 'SM_Bld_Preset_Blacksmith_01_Optimized', 'SM_Bld_Preset_House_01_A_Optimized',
    'SM_Bld_Preset_House_03_Optimized', 'SM_Bld_Preset_House_05_Optimized', 'SM_Bld_Preset_House_07_Optimized',
    'SM_Bld_Preset_House_09_A_Optimized', 'SM_Bld_Preset_Hut_01_Optimized', 'SM_Bld_Wooden_Tower_01',
    # Nature
    'SM_Env_Tree_Round_01', 'SM_Env_Tree_Round_02', 'SM_Env_Tree_Large_01', 'SM_Env_Tree_Thin_01', 'SM_Env_Tree_Dead_01',
    'SM_Env_Tree_Pine_Cluster_01', 'SM_Env_Bush_Cluster_01', 'SM_Env_Bush_Cluster_03', 'SM_Env_Hedge_01',
    'SM_Env_Rock_01', 'SM_Env_Rock_02', 'SM_Env_Rock_03', 'SM_Env_StoneWall_01', 'SM_Env_StoneWall_02', 'SM_Env_StoneWall_Pillar_01',
    # Props
    'SM_Prop_Barrel_01', 'SM_Prop_Barrel_Stack_01', 'SM_Prop_Crate_Stack_01', 'SM_Prop_Crate_Wood_01', 'SM_Prop_Hay_Bale_01',
    'SM_Prop_Hay_Cart_01', 'SM_Prop_Sack_Stack_01', 'SM_Prop_Fence_01', 'SM_Prop_Fence_02', 'SM_Prop_Street_Lamp_01',
    'SM_Prop_Torch_01', 'SM_Prop_Well_01', 'SM_Prop_Market_Stall_01', 'SM_Prop_Market_Stall_03', 'SM_Prop_Banner_01',
    'SM_Prop_Battle_Banner_01', 'SM_Prop_Flag_Pole_01', 'SM_Prop_Spike_Fortification_01', 'SM_Prop_Spike_Wall_01',
    'SM_Prop_Log_01', 'SM_Prop_Ground_Logs_01',
]


def main() -> None:
    archive = zipfile.ZipFile(sys.argv[1])
    wanted = sys.argv[2:] or DEFAULT
    names = set(archive.namelist())
    prefabs = {}
    for name in names:
        if '/Prefabs/' in name and name.endswith('.tscn'):
            prefabs[Path(name).stem] = name
    queue = []
    for item in wanted:
        if '/' in item:
            # A file path inside the pack (e.g. Textures/Ground/X.png) rather than a prefab name.
            member = PREFIX + 'Assets/PolygonFantasyKingdom/' + item
            queue.append(member)
            if item.endswith('.png'): queue.append(member + '.import')
            continue
        if item not in prefabs:
            print('MISSING prefab', item)
            continue
        queue.append(prefabs[item])
    seen = set()
    copied = skipped = 0
    while queue:
        member = queue.pop()
        if member in seen or member not in names:
            if member not in names: print('MISSING file', member)
            continue
        seen.add(member)
        data = archive.read(member)
        target = PROJECT / 'assets' / 'synty' / 'fantasy_kingdom' / member.split('/PolygonFantasyKingdom/', 1)[1]
        target.parent.mkdir(parents=True, exist_ok=True)
        if member.endswith(('.tscn', '.tres', '.import')):
            text = data.decode('utf-8')
            # Synty's prefabs spell the folder both "Assets" and "assets".
            for path in re.findall(r'res://[Aa]ssets/PolygonFantasyKingdom/[^"\s]+', text):
                dep = PREFIX + 'Assets/PolygonFantasyKingdom/' + path[len(OLD):]
                queue.append(dep)
                if dep.endswith('.png'): queue.append(dep + '.import')
            data = re.sub(r'res://[Aa]ssets/PolygonFantasyKingdom/', NEW, text).encode('utf-8')
        elif b'res://' in data:
            # Binary resources store paths with a length prefix; the new prefix is exactly as long
            # as the old one, so it can be swapped in place without corrupting the file.
            if len(OLD) != len(NEW) or re.search(rb'res://(?![Aa]ssets/PolygonFantasyKingdom/)', data):
                print('SKIPPED (embeds a path)', member)
                skipped += 1
                continue
            for path in re.findall(rb'res://[Aa]ssets/PolygonFantasyKingdom/[!-~]+?\.(?:png|tres|res)', data):
                dep = PREFIX + 'Assets/PolygonFantasyKingdom/' + path.decode()[len(OLD):]
                queue.append(dep)
                if dep.endswith('.png'): queue.append(dep + '.import')
            data = re.sub(rb'res://[Aa]ssets/PolygonFantasyKingdom/', NEW.encode(), data)
        target.write_bytes(data)
        copied += 1
    print(f'copied {copied} files, skipped {skipped}')


if __name__ == '__main__':
    main()
