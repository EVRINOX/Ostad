"""Original mobile-oriented vehicles, generated in Blender 4.3; no external assets."""
import bpy
import math
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/"assets/vehicles"
OUT.mkdir(parents=True,exist_ok=True)

def rgb(s):
    def linear(v): return v/12.92 if v<=.04045 else ((v+.055)/1.055)**2.4
    return tuple(linear(int(s[i:i+2],16)/255) for i in (0,2,4))+(1,)

def material(name,color,rough=.65,metal=.0):
    m=bpy.data.materials.new(name); m.use_nodes=True
    p=m.node_tree.nodes.get("Principled BSDF")
    p.inputs["Base Color"].default_value=rgb(color)
    p.inputs["Roughness"].default_value=rough
    p.inputs["Metallic"].default_value=metal
    m.diffuse_color=rgb(color)
    return m

def finish(obj,name,mat,bevel=.0):
    obj.name=name; obj.data.materials.append(mat)
    if bevel:
        mod=obj.modifiers.new("Small edge radius","BEVEL"); mod.width=bevel; mod.segments=2
        normal=obj.modifiers.new("Weighted normals","WEIGHTED_NORMAL")
        bpy.context.view_layer.objects.active=obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.ops.object.modifier_apply(modifier=normal.name)
    return obj

def box(name,loc,dimensions,mat,bevel=.035):
    bpy.ops.mesh.primitive_cube_add(size=1,location=loc)
    o=bpy.context.object; o.dimensions=dimensions
    bpy.ops.object.transform_apply(location=False,rotation=False,scale=True)
    return finish(o,name,mat,bevel)

def loft(name,sections,mat,bevel=.02):
    # Sections: y, half width, bottom z, top z. Chamfered cross sections.
    verts=[]
    for y,w,z0,z1 in sections:
        c=min(w*.18,(z1-z0)*.22)
        verts += [(-w+c,y,z0),(w-c,y,z0),(w,y,z0+c),(w,y,z1-c),(w-c,y,z1),(-w+c,y,z1),(-w,y,z1-c),(-w,y,z0+c)]
    faces=[tuple(reversed(range(8)))]
    for k in range(len(sections)-1):
        for j in range(8):
            a=k*8+j; b=k*8+(j+1)%8
            faces.append((a,b,b+8,a+8))
    faces.append(tuple(range((len(sections)-1)*8,len(sections)*8)))
    mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
    o=bpy.data.objects.new(name,mesh);bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active=o
    return finish(o,name,mat,bevel)

def cylinder(name,loc,radius,depth,mat):
    bpy.ops.mesh.primitive_cylinder_add(vertices=16,radius=radius,depth=depth,location=loc,rotation=(0,math.pi/2,0))
    o=bpy.context.object
    for face in o.data.polygons:
        face.use_smooth=len(face.vertices)==4
    return finish(o,name,mat,.012)

def wheels(width,axles,radius,depth,center_front=False):
    for y in axles:
        for side in (-1,1):
            x=side*(width/2-depth/2)
            cylinder("Tire",(x,y,radius),radius,depth,TIRE)
            cylinder("Rim",(x+side*(depth/2+.012),y,radius),radius*.55,.035,ALLOY)
            cylinder("Hub",(x+side*(depth/2+.035),y,radius),radius*.22,.04,DARK)
    if center_front:
        y=center_front
        cylinder("Front tire",(0,y,radius),radius,depth,TIRE)
        cylinder("Front rim",(.09,y,radius),radius*.52,.045,ALLOY)

def lamps(width,front,rear,z):
    for side in (-1,1):
        x=side*width*.36
        box("Headlamp",(x,front,z),(width*.21,.045,.15),LAMP,.025)
        box("Tail light",(x,rear,z),(width*.17,.045,.14),RED,.02)
    box("Plate",(0,rear-.03,z-.17),(.30,.03,.105),PLATE,.012)

def cab(width,y,z,paint,depth=1.5):
    loft("Cab body",[(y-depth*.52,width*.47,z,z+.75),(y+depth*.52,width*.48,z,z+.73)],paint)
    loft("Cab greenhouse",[(y-depth*.45,width*.44,z+.72,z+1.45),(y+depth*.32,width*.40,z+.72,z+1.48),(y+depth*.49,width*.39,z+.73,z+1.23)],GLASS,.035)
    box("Cab roof",(0,y-.1,z+1.47),(width*.86,depth*.74,.12),paint,.055)
    for s in (-1,1):
        box("B pillar",(s*width*.405,y-.1,z+1.06),(.075,.09,.70),paint,.012)
        box("Mirror",(s*(width*.50+.07),y+.25,z+1.02),(.17,.17,.13),DARK,.02)
        box("Door handle",(s*width*.475,y-.25,z+.67),(.035,.19,.06),ALLOY,.01)

def cng():
    paint=material("CNG green","28684B",.42,.23)
    loft("Pressed steel lower body",[(-1.23,.62,.34,.96),(-.72,.70,.30,1.02),(.80,.63,.32,.89),(1.28,.38,.40,.78)],paint,.045)
    loft("Canvas roof",[(-1.14,.65,1.58,1.72),(-.56,.70,1.66,1.80),(.55,.62,1.60,1.73),(.89,.49,1.53,1.65)],DARK,.045)
    loft("Sloped windscreen",[(.58,.46,.88,1.42),(1.0,.34,.83,1.33)],GLASS,.025)
    for side in (-1,1):
        box("Canopy uprights",(side*.59,-1.12,1.29),(.11,.12,.64),DARK)
        box("Door rail",(side*.65,-.35,1.00),(.09,1.20,.12),paint)
        box("Rear window",(side*.64,-.80,1.27),(.045,.47,.41),GLASS)
        box("Mirror",(side*.73,.55,1.39),(.15,.13,.12),ALLOY)
    box("Rear panel",(0,-1.24,1.27),(1.14,.08,.49),DARK)
    box("Rear glass",(0,-1.30,1.28),(.65,.035,.30),GLASS)
    wheels(1.40,[-.80],.30,.18,1.0)
    box("Headlamp",(0,1.31,.73),(.38,.045,.24),LAMP)
    lamps(1.25,1.26,-1.27,.69)

def pickup(laguna=False):
    w=1.72; length=4.65
    paint=material("Laguna cream" if laguna else "Pickup navy","C2B398" if laguna else "244C67",.44,.22)
    loft("Chassis",[(-2.30,.79,.37,.68),(2.20,.81,.37,.68)],DARK)
    loft("Hood",[(.90,.79,.58,1.14),(2.25,.75,.60,1.02)],paint,.06)
    cab(w,.95,.38,paint,1.70)
    box("Cargo deck",(0,-1.10,.76),(1.55,2.15,.24),paint,.04)
    for side in (-1,1):
        box("Bed side",(side*.78,-1.11,1.00),(.13,2.12,.46),paint)
        if laguna:
            for y in (-2.11,-.13):
                box("Canopy pillar",(side*.78,y,1.65),(.09,.10,1.28),ALLOY,.016)
            box("Bench",(side*.53,-1.09,1.07),(.44,1.97,.16),DARK)
            box("Canopy upper rail",(side*.78,-1.10,2.20),(.08,2.16,.10),ALLOY)
            box("Passenger side",(side*.79,-1.12,1.61),(.065,.95,.61),GLASS,.015)
    box("Tailgate",(0,-2.20,1.02),(1.56,.14,.46),paint)
    if laguna:
        box("Passenger roof",(0,-1.10,2.31),(1.78,2.32,.16),paint,.055)
        box("Entry step",(0,-2.34,.45),(1.32,.27,.09),ALLOY,.02)
    wheels(w,[-1.43,1.56],.37,.25)
    lamps(w,2.27,-2.28,.89)
    box("Front grille",(0,2.28,.79),(.75,.04,.25),DARK,.025)

def bus():
    w=2.44; paint=material("Bus cream","D6CAAA",.50,.16)
    accent=material("Bus blue","285B78",.47,.2)
    loft("Coach shell",[(-4.28,1.13,.48,3.02),(-3.95,1.22,.43,3.25),(3.82,1.22,.43,3.25),(4.23,1.09,.53,3.00)],paint,.07)
    for side in (-1,1):
        box("Body stripe",(side*1.223,0,1.28),(.025,8.15,.34),accent,.008)
        for i in range(6):
            y=-3.35+i*1.22
            box("Passenger window",(side*1.232,y,2.40),(.040,1.04,.73),GLASS,.016)
        box("Entry door",(side*1.233,3.40,1.66),(.05,.72,1.55),GLASS,.025)
        box("Mirror",(side*1.36,3.54,2.54),(.28,.26,.29),DARK,.025)
    box("Windscreen",(0,4.25,2.46),(1.96,.055,1.05),GLASS,.065)
    box("Back window",(0,-4.30,2.47),(1.75,.05,.82),GLASS,.055)
    box("Destination panel",(0,4.19,3.00),(1.66,.04,.23),DARK,.02)
    box("Bumper",(0,4.25,.53),(2.12,.26,.20),accent,.04)
    wheels(w,[-2.55,2.67],.56,.32)
    lamps(w,4.30,-4.36,.98)

def ev():
    w=1.87; paint=material("Electric pearl","CFD3D5",.34,.34)
    loft("Aerodynamic body",[(-2.27,.82,.33,.83),(-1.60,.93,.29,.98),(1.27,.92,.30,.91),(2.26,.73,.33,.71)],paint,.065)
    loft("Glass cabin",[(-1.41,.73,.87,1.03),(-.64,.83,.88,1.45),(.64,.80,.88,1.45),(1.30,.75,.88,1.06)],GLASS,.035)
    box("Roof",(0,-.05,1.46),(1.34,1.16,.055),DARK,.025)
    for side in (-1,1):
        box("Pillar",(side*.80,-.08,1.15),(.055,.085,.52),paint,.01)
        box("Mirror",(side*.97,.78,1.10),(.22,.18,.13),paint,.025)
        for y in (-.62,.48):
            box("Flush handle",(side*.934,y,.80),(.028,.18,.045),ALLOY,.006)
    wheels(w,[-1.42,1.38],.35,.24)
    lamps(w,2.24,-2.29,.67)
    box("Rear light strip",(0,-2.31,.77),(1.36,.032,.065),RED,.015)

def reset():
    bpy.ops.object.select_all(action="SELECT");bpy.ops.object.delete(use_global=False)
    for mesh in list(bpy.data.meshes):
        if mesh.users==0:bpy.data.meshes.remove(mesh)

def export(name,builder):
    reset(); builder()
    objs=[o for o in bpy.context.scene.objects if o.type=="MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:o.select_set(True)
    bpy.context.view_layer.objects.active=objs[0]
    bpy.ops.object.join()
    o=bpy.context.object; o.name=name
    bpy.ops.object.transform_apply(location=True,rotation=True,scale=True)
    o.data.calc_loop_triangles()
    print("OSTAD",name,len(o.data.loop_triangles),"triangles",len(o.data.materials),"materials")
    bpy.ops.export_scene.gltf(filepath=str(OUT/f"{name}.glb"),export_format="GLB",use_selection=True,export_yup=True)

DARK=material("Dark trim","202626",.78)
GLASS=material("Tinted glazing","344D53",.22,.28)
TIRE=material("Rubber","181B1A",.93)
ALLOY=material("Wheel and metal","A4A59E",.38,.68)
LAMP=material("Headlight","E6DBC0",.24,.15)
RED=material("Tail light","9F2D2D",.28,.1)
PLATE=material("Registration plate","D1D2C2",.74)
for name,builder in [("cng",cng),("laguna",lambda:pickup(True)),("pickup",pickup),("bus",bus),("electric_sedan",ev)]:
    export(name,builder)
