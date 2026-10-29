"""Run with Blender --background --python. Does not edit the downloaded FBX."""
import bpy, json, sys
from pathlib import Path
project=Path(__file__).resolve().parents[2]
args=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
source=project/'assets/animations/source'/ (args[0] if args else 'one_hand_sword_combo.fbx')
output=source.with_suffix('.json')
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.fbx(filepath=str(source),use_anim=False)
rest_rig=next(o for o in bpy.data.objects if o.type=='ARMATURE')
def matrix(m): return [float(m[row][col]) for row in range(4) for col in range(4)]
rest={b.name:matrix(rest_rig.matrix_world@b.matrix_local) for b in rest_rig.data.bones}
before=set(bpy.data.objects)
bpy.ops.import_scene.fbx(filepath=str(source))
rig=next(o for o in bpy.data.objects if o.type=='ARMATURE' and o not in before)
fps=bpy.context.scene.render.fps/bpy.context.scene.render.fps_base
start,end=map(round,rig.animation_data.action.frame_range)
frames=[]
for frame in range(start,end+1):
 bpy.context.scene.frame_set(frame)
 # Remove planar object motion; the networked CharacterBody owns displacement.
 offset=rig.matrix_world.translation.copy()
 offset.z=0
 poses={}
 for b in rig.pose.bones:
  transform=rig.matrix_world@b.matrix
  transform.translation-=offset
  poses[b.name]=matrix(transform)
 frames.append({'time':(frame-start)/fps,'bones':poses})
data={'source':source.name,'fps':fps,'length':(end-start)/fps,'in_place':True,'rest':rest,'frames':frames}
output.write_text(json.dumps(data,separators=(',',':')),encoding='utf-8')
print('SWORD_SAMPLED',len(frames),'frames',data['length'],'seconds')
