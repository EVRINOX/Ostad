"""Run with Blender: --python tools/import_artist_assets.py -- <unpacked assets directory>.
Optimizes the supplied CC BY models; does not create replacement vehicle geometry.
"""
from pathlib import Path
from math import pi
import sys, math
import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
SOURCE = Path(sys.argv[sys.argv.index("--") + 1])
STATS = {}

def load_model(folder):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(SOURCE / folder / "scene.gltf"))
    return [o for o in bpy.context.scene.objects if o.type == "MESH"]

def bounds(objs):
    pts = [o.matrix_world @ Vector(v) for o in objs for v in o.bound_box]
    return Vector((min(v[i] for v in pts) for i in range(3))), Vector((max(v[i] for v in pts) for i in range(3)))

def flatten(objs, rotation=0.0, length=None, height=None):
    rot = Matrix.Rotation(rotation,4,"Z")
    for o in objs:
        mat = rot @ o.matrix_world
        o.parent = None
        o.matrix_world = Matrix.Identity(4)
        o.data.transform(mat)
    bpy.context.view_layer.update()
    lo,hi = bounds(objs)
    scale = (length / (hi.y-lo.y)) if length else (height / (hi.z-lo.z)) if height else 1.0
    center = Vector(((lo.x+hi.x)/2,(lo.y+hi.y)/2,lo.z))
    for o in objs:
        o.data.transform(Matrix.Scale(scale,4) @ Matrix.Translation(-center))
    bpy.context.view_layer.update()

def decimate(o, target):
    count = sum(len(p.vertices)-2 for p in o.data.polygons)
    if count <= target:
        return
    bpy.context.view_layer.objects.active=o
    m=o.modifiers.new("Mobile mesh reduction","DECIMATE")
    m.ratio=max(0.001,target / count)
    bpy.ops.object.modifier_apply(modifier=m.name)

def reduce(objs, target, minimum=60):
    total=sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in objs)
    for o in objs:
        n=sum(len(p.vertices)-2 for p in o.data.polygons)
        decimate(o,max(minimum,round(n*target/total)))

def select(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]

def join(objs, name):
    select(objs)
    bpy.ops.object.join()
    o=bpy.context.view_layer.objects.active
    o.name=name
    return o

def shrink_images(maximum):
    for im in list(bpy.data.images):
        if not im.has_data or im.size[0] == 0 or im.size[1] == 0: continue
        ratio=min(1,maximum/max(im.size))
        if ratio<1:
            im.scale(max(1,round(im.size[0]*ratio)),max(1,round(im.size[1]*ratio)))
            im.pack()

def atlas_cng(objs):
    # All opaque CNG UVs occupy [0,1]. Combine author textures into one padded atlas.
    glass=[o for o in objs if o.data.materials[0].name=="glass"]
    solid=[o for o in objs if o not in glass]
    mats=list(dict.fromkeys(o.data.materials[0] for o in solid))
    tile=256; pad=4; cols=5; rows=math.ceil(len(mats)/cols)
    # Power-of-two atlas for mobile texture sampling.
    width=height=2048
    pixels=np.ones((height,width,4),dtype=np.float32)
    idx={m:i for i,m in enumerate(mats)}
    for i,m in enumerate(mats):
        node=next(x for x in m.node_tree.nodes if x.type=="BSDF_PRINCIPLED")
        slot=node.inputs["Base Color"]; n=tile-2*pad
        if slot.is_linked and slot.links[0].from_node.type=="TEX_IMAGE":
            im=slot.links[0].from_node.image.copy(); im.scale(n,n)
            a=np.empty(n*n*4,dtype=np.float32); im.pixels.foreach_get(a)
            a=a.reshape((n,n,4)); bpy.data.images.remove(im)
        else:
            rgba=np.array(slot.default_value,dtype=np.float32)
            # Blender colors are linear; image values are sRGB.
            rgba[:3]=np.where(rgba[:3]<=0.0031308,12.92*rgba[:3],1.055*rgba[:3]**(1/2.4)-0.055)
            a=np.broadcast_to(rgba,(n,n,4))
        x,y=i%cols*tile,i//cols*tile
        pixels[y:y+tile,x:x+tile,:]=np.pad(a,((pad,pad),(pad,pad),(0,0)),mode="edge")
    im=bpy.data.images.new("Artist_CNG_albedo_atlas",width,height,alpha=False)
    im.colorspace_settings.name="sRGB"
    im.pixels.foreach_set(pixels.ravel())
    im.pack()
    material=bpy.data.materials.new("CNG textured exterior")
    material.use_nodes=True
    bsdf=material.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value=0.66
    tex=material.node_tree.nodes.new("ShaderNodeTexImage");tex.image=im
    material.node_tree.links.new(tex.outputs["Color"],bsdf.inputs["Base Color"])
    for o in solid:
        i=idx[o.data.materials[0]]; x,y=i%cols*tile,i//cols*tile
        uv=o.data.uv_layers.active
        for v in uv.data:
            v.uv=((x+pad+min(1,max(0,v.uv.x))*(tile-2*pad))/width,(y+pad+min(1,max(0,v.uv.y))*(tile-2*pad))/height)
        o.data.materials.clear();o.data.materials.append(material)
    if glass:
        m=glass[0].data.materials[0]; node=next(x for x in m.node_tree.nodes if x.type=="BSDF_PRINCIPLED")
        node.inputs["Base Color"].default_value=(0.22,0.32,0.35,1)
        node.inputs["Alpha"].default_value=0.30
        node.inputs["Roughness"].default_value=0.22
    return objs

def export_model(objs, file, name, limit=512):
    out=ROOT/"assets"/file;out.parent.mkdir(parents=True,exist_ok=True)
    shrink_images(limit)
    o=join(objs,name)
    bpy.ops.export_scene.gltf(filepath=str(out),export_format="GLB",use_selection=True,
                             export_image_format="JPEG",export_jpeg_quality=82,
                             export_normals=True,export_tangents=False,export_animations=False)
    lo,hi=bounds([o])
    tris=sum(len(p.vertices)-2 for p in o.data.polygons)
    STATS[str(file)]={"triangles":tris,"materials":len(o.data.materials),"dimensions_godot":[round(hi.x-lo.x,3),round(hi.z-lo.z,3),round(hi.y-lo.y,3)],"bytes":out.stat().st_size}
    print("RESULT",file,STATS[str(file)],flush=True)

# Source CNG includes stray tree meshes; not part of the vehicle.
objs=[o for o in load_model("cng") if not o.name.startswith("tree_")]
flatten(objs,pi/2,length=2.65)
reduce(objs,19000)
atlas_cng(objs)
export_model(objs,"vehicles/cng.glb","CNG",2048)

# Re-import instead of modifying the player asset; keeps the source surface textures.
objs=[o for o in load_model("cng") if not o.name.startswith("tree_")]
flatten(objs,pi/2,length=2.65)
reduce(objs,2400,minimum=12)
atlas_cng(objs)
export_model(objs,"vehicles/cng_traffic.glb","CNGTraffic",512)

objs=load_model("bus")
flatten(objs,pi,length=8.7)
export_model(objs,"vehicles/bus.glb","Bus",256)

objs=load_model("tatra_815_dump_truck")
flatten(objs,pi,length=7.4)
reduce(objs,16000)
export_model(objs,"vehicles/dump_truck.glb","DumpTruck",512)

# Four of the 20 static source characters. Lower the T-pose arms, preserve artist textures.
for i in [1,4,7,12]:
    objs=load_model("20_npc_characters_pack_-_lowpoly")
    o=next(o for o in objs if o.name.startswith(f"NPC {i:02d}"))
    flatten([o],height=1.74)
    for v in o.data.vertices:
        x,y,z=v.co
        side=1 if x>=0 else -1
        weight=max(0,min(1,(abs(x)-0.20)/0.18)) if z>1.05 else 0
        if weight:
            pivot=Vector((side*0.20,y,1.35))
            delta=v.co-pivot
            v.co=pivot+Matrix.Rotation(side*math.radians(73)*weight,3,"Y")@delta
    o.data.update()
    decimate(o,2200)
    export_model([o],f"people/passenger_{i:02d}.glb",f"Passenger{i:02d}",512)

objs=load_model("floating_garden_bus_shelter")
flatten(objs,pi/2,height=2.45)
export_model(objs,"scenery/bus_shelter.glb","BusShelter",512)

import json
(ROOT/"assets/artist_asset_stats.json").write_text(json.dumps(STATS,indent=2)+"\n")
