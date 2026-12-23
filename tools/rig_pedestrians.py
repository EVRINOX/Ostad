"""Rig the four OWNER-supplied CC BY character meshes; original hand-keyed loops.
Run: blender -b -t 2 --python tools/rig_pedestrians.py
No generated character images or downloaded models. Weighting is tailored to these
already-posed meshes, not a general auto-rigger.
"""
import bpy, math
from pathlib import Path
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
def clamp(t): return max(0,min(1,t))
def mix_weights(a,b,t):return {a:1-t,b:t}
def make(src,out,officer=False):
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    bpy.ops.import_scene.gltf(filepath=str(src))
    obj=next(o for o in bpy.context.scene.objects if o.type=='MESH')
    bpy.context.view_layer.objects.active=obj;obj.select_set(True)
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    arm_data=bpy.data.armatures.new('PedestrianRig')
    arm=bpy.data.objects.new('PedestrianRig',arm_data);bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active=arm;arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    def bone(name,head,tail,parent=None):
        b=arm_data.edit_bones.new(name);b.head=head;b.tail=tail
        if parent:b.parent=arm_data.edit_bones[parent]
    bone('pelvis',(0,0,.88),(0,0,1.05))
    bone('spine',(0,0,1.05),(0,0,1.43),'pelvis')
    bone('head',(0,0,1.43),(0,0,1.73),'spine')
    for s,sign in [('L',-1),('R',1)]:
        hip=sign*.10
        bone('thigh'+s,(hip,0,.88),(hip,0,.47),'pelvis')
        bone('shin'+s,(hip,0,.47),(hip,0,.12),'thigh'+s)
        bone('foot'+s,(hip,0,.12),(hip,-.13,.06),'shin'+s)
        bone('arm'+s,(sign*.22,0,1.39),(sign*.33,0,1.04),'spine')
        bone('forearm'+s,(sign*.33,0,1.04),(sign*.40,0,.68),'arm'+s)
    bpy.ops.object.mode_set(mode='OBJECT')
    groups={b.name:obj.vertex_groups.new(name=b.name) for b in arm_data.bones}
    for v in obj.data.vertices:
        x,y,z=v.co;side='L' if x<0 else 'R';ax=abs(x)
        if ax>.25 and z>.54 and z<1.48:
            # blend at the shoulders, elbow and wrist; retain original topology.
            blend=clamp((ax-.25)/.08)
            elbow=clamp((1.13-z)/.18)
            w={'spine':1-blend,'arm'+side:blend*(1-elbow),'forearm'+side:blend*elbow}
        elif z<.89:
            if z<.20:w=mix_weights('foot'+side,'shin'+side,clamp((z-.10)/.10))
            elif z<.57:w=mix_weights('shin'+side,'thigh'+side,clamp((z-.38)/.18))
            else:w=mix_weights('thigh'+side,'pelvis',clamp((z-.76)/.13))
        elif z<1.11:w=mix_weights('pelvis','spine',clamp((z-.89)/.22))
        elif z>1.37:w=mix_weights('spine','head',clamp((z-1.37)/.12))
        else:w={'spine':1}
        for k,weight in w.items():
            if weight>0:groups[k].add([v.index],weight,'REPLACE')
    obj.parent=arm
    mod=obj.modifiers.new('Skin','ARMATURE');mod.object=arm
    if officer:
        # Fictional traffic officer uniform variant on the artist mesh.
        for name,col in [('Navy',(.055,.095,.14,1)),('Reflective vest',(.57,.72,.13,1)),('Reflective band',(.77,.79,.72,1))]:
            mat=bpy.data.materials.new(name);mat.diffuse_color=col;obj.data.materials.append(mat)
        for face in obj.data.polygons:
            c=face.center
            if .18<c.z<.88 and abs(c.x)<.24:face.material_index=1
            elif .97<c.z<1.41 and abs(c.x)<.23:face.material_index=3 if 1.12<c.z<1.18 else 2
            elif .95<c.z<1.42 and abs(c.x)>.23:face.material_index=1
    scene=bpy.context.scene;scene.render.fps=30
    for p in arm.pose.bones:p.rotation_mode='XYZ'
    def action(name,frames,pose):
        arm.animation_data_create()
        act=bpy.data.actions.new(name);arm.animation_data.action=act
        for frame in frames:
            for p in arm.pose.bones:p.rotation_euler=(0,0,0)
            pose(frame)
            for p in arm.pose.bones:p.keyframe_insert('rotation_euler',frame=frame,group=p.name)
        # NLA tracks export independent named animations.
        arm.animation_data.action=None
        track=arm.animation_data.nla_tracks.new();track.name=name
        track.strips.new(name,1,act);track.mute=True
    def walk(frame):
        t=(frame-1)/30*2*math.pi
        for s,phase in [('L',0),('R',math.pi)]:
            wave=math.sin(t+phase)
            arm.pose.bones['thigh'+s].rotation_euler.x=.36*wave
            arm.pose.bones['shin'+s].rotation_euler.x=-.52*max(0,-wave)
            arm.pose.bones['foot'+s].rotation_euler.x=.12*wave
            arm.pose.bones['arm'+s].rotation_euler.x=-.28*wave
            arm.pose.bones['forearm'+s].rotation_euler.x=.12+.08*wave
        arm.pose.bones['spine'].rotation_euler.z=.035*math.sin(t)
    def idle(frame):
        t=(frame-1)/60*2*math.pi
        arm.pose.bones['spine'].rotation_euler.x=.018*math.sin(t)
        arm.pose.bones['head'].rotation_euler.z=.075*math.sin(t)
    def direct(frame):
        t=(frame-1)/60*2*math.pi
        arm.pose.bones['armR'].rotation_euler.x=-1.0+.22*math.sin(t)
        arm.pose.bones['forearmR'].rotation_euler.x=-.36
        arm.pose.bones['head'].rotation_euler.z=.12*math.sin(t)
    action('Walk',range(1,32,3),walk)
    action('Idle',range(1,62,6),idle)
    if officer:action('DirectTraffic',range(1,62,6),direct)
    for track in arm.animation_data.nla_tracks:track.mute=False
    bpy.ops.object.select_all(action='DESELECT');obj.select_set(True);arm.select_set(True)
    bpy.context.view_layer.objects.active=arm
    bpy.ops.export_scene.gltf(filepath=str(out),export_format='GLB',use_selection=True,export_animations=True,export_animation_mode='NLA_TRACKS',export_image_format='JPEG',export_jpeg_quality=80)
    print('RIGGED',out)
for i in (1,4,7,12):
    src=ROOT/f'assets/people/passenger_{i:02d}.glb'
    make(src,ROOT/f'assets/people/walker_{i:02d}.glb')
make(ROOT/'assets/people/passenger_04.glb',ROOT/'assets/people/traffic_officer.glb',True)
