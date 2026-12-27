"""Add original low-poly wipers, door hardware and rear hatch catches to existing buses.

No new material, texture, node or surface. Preserve all artist geometry, wheel nodes,
UVs, shader codes and dimensions; use measured surface intersections for fit.
Run once on baseline GLBs (or after rebuilding the original conversion).
"""
import json
import struct
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
DIM = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def refine(path, glass_bottom, blade_top):
    raw = path.read_bytes()
    n = struct.unpack_from("<I", raw, 12)[0]
    doc = json.loads(raw[20:20+n])
    if doc.get("extras", {}).get("ostad_hardware_v1"):
        return
    binary = bytearray(raw[28+n:])
    primitive = next(m for m in doc["meshes"] if m["name"] == "body")["primitives"][0]

    def read(i):
        a = doc["accessors"][i]
        v = doc["bufferViews"][a["bufferView"]]
        assert "byteStride" not in v
        return np.frombuffer(bytes(binary), TYPES[a["componentType"]], a["count"]*DIM[a["type"]],
                             v.get("byteOffset", 0)+a.get("byteOffset", 0)).reshape(-1, DIM[a["type"]])

    attrs = {k: read(i) for k, i in primitive["attributes"].items()}
    indices = read(primitive["indices"]).ravel()
    tris = attrs["POSITION"][indices.reshape(-1, 3)]
    verts, normals, colors, codes, added_indices = [], [], [], [], []

    def surface(axis, u, v, sign):
        t = tris[:, :, [i for i in range(3) if i != axis]]
        a, b, c = t[:, 0], t[:, 1], t[:, 2]
        ab, ac, ap = b-a, c-a, np.array([u,v])-a
        det = ab[:,0]*ac[:,1]-ab[:,1]*ac[:,0]
        valid = abs(det)>1e-8
        d = np.where(valid,det,1)
        w = (ap[:,0]*ac[:,1]-ap[:,1]*ac[:,0])/d
        q = (ab[:,0]*ap[:,1]-ab[:,1]*ap[:,0])/d
        valid &= (w>=-1e-5)&(q>=-1e-5)&(w+q<=1.00001)
        z = tris[:,0,axis]+w*(tris[:,1,axis]-tris[:,0,axis])+q*(tris[:,2,axis]-tris[:,0,axis])
        if not valid.any():
            raise ValueError(f"No surface: {path.name} {axis} {u} {v}")
        return (max if sign>0 else min)(z[valid])

    def rod(a,b,width,depth,tone,code=1):
        a,b=np.array(a),np.array(b)
        axis=(b-a)/np.linalg.norm(b-a)
        normal=np.array([0.,0.,1.])
        if abs(axis@normal)>.95:
            normal=np.array([1.,0.,0.])
        u=np.cross(axis,normal);u*=width*.5/np.linalg.norm(u)
        v=np.cross(axis,u);v*=depth*.5/np.linalg.norm(v)
        corners=[a+u+v,a-u+v,a-u-v,a+u-v,b+u+v,b-u+v,b-u-v,b+u-v]
        for ids in [(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
            p=np.array([corners[i] for i in ids]);n=np.cross(p[1]-p[0],p[2]-p[0])
            n/=np.linalg.norm(n)
            if np.dot(n,p.mean(0)-(a+b)*.5)<0:
                p=p[[0,3,2,1]];n=-n
            offset=len(verts)+len(attrs["POSITION"])
            verts.extend(p);normals.extend([n]*4);colors.extend([tone]*4);codes.extend([[code,0]]*4)
            added_indices.extend([offset,offset+1,offset+2,offset,offset+2,offset+3])

    def front(x,y,offset=.025):
        return (x,y,surface(2,x,y,-1)-offset)

    # Two independently mounted arms. Segment each blade to follow the curved windshield.
    for sign in [-1,1]:
        pivot=front(sign*.54,glass_bottom,.017)
        elbow=front(sign*.27,glass_bottom+.31,.041)
        upper=front(sign*.43,blade_top,.036)
        lower=front(sign*.16,glass_bottom+.21,.027)
        rod(pivot,elbow,.024,.019,(33,36,38,255))
        rod(elbow,upper,.019,.014,(45,49,48,255))
        points=[np.array(lower)+(np.array(upper)-lower)*k/4 for k in range(5)]
        points=[front(p[0],p[1],.020) for p in points]
        for a,b in zip(points,points[1:]):
            rod(a,b,.034,.018,(22,25,25,255))
    # Low profile side hatch grab handles; measured against the actual flanks.
    length=float(np.ptp(attrs["POSITION"][:,2]))
    for side in [-1,1]:
        for z in [length*.18,length*.36]:
            for a,b in [(z-.11,z+.11)]:
                y=1.05
                a1=(surface(0,y,a,side)+side*.012,y,a)
                b1=(surface(0,y,b,side)+side*.012,y,b)
                rod(a1,b1,.040,.028,(52,53,52,255))
    # All new details share the current body material and shader's existing metal/rubber code.
    new={"POSITION":np.array(verts,dtype=np.float32),"NORMAL":np.array(normals,dtype=np.float32),
         "COLOR_0":np.array(colors,dtype=np.uint8),"TEXCOORD_0":np.zeros((len(verts),2),dtype=np.float32),
         "TEXCOORD_1":np.array(codes,dtype=np.float32)}
    assert len(verts)+len(attrs["POSITION"])<65536
    assert len(added_indices)//3 <= 200

    def append(original, array):
        prev=doc["accessors"][original]
        while len(binary)%4: binary.append(0)
        offset=len(binary);blob=array.tobytes();binary.extend(blob)
        vi=len(doc["bufferViews"]);doc["bufferViews"].append({"buffer":0,"byteOffset":offset,"byteLength":len(blob)})
        result={k:v for k,v in prev.items() if k not in ["bufferView","byteOffset","min","max","count"]}
        result.update(bufferView=vi,count=len(array))
        if "min" in prev:
            result["min"]=array.min(0).tolist()
            result["max"]=array.max(0).tolist()
        ai=len(doc["accessors"]);doc["accessors"].append(result)
        return ai

    for key,i in primitive["attributes"].items():
        primitive["attributes"][key]=append(i,np.concatenate([attrs[key],new[key]]))
    i=primitive["indices"]
    primitive["indices"]=append(i,np.concatenate([indices,np.array(added_indices,dtype=indices.dtype)]).reshape(-1,1))
    # The old accessors remain valid but unused. Compact buffer to keep the package small.
    used={p["indices"] for mesh in doc["meshes"] for p in mesh["primitives"]}
    used.update(i for mesh in doc["meshes"] for p in mesh["primitives"] for i in p["attributes"].values())
    used=sorted(used)
    remap={old:i for i,old in enumerate(used)}
    for mesh in doc["meshes"]:
        for p in mesh["primitives"]:
            p["indices"]=remap[p["indices"]]
            p["attributes"]={k:remap[v] for k,v in p["attributes"].items()}
    doc["accessors"]=[doc["accessors"][i] for i in used]
    views=sorted({a["bufferView"] for a in doc["accessors"]}|{i["bufferView"] for i in doc.get("images",[]) if "bufferView" in i})
    remap={old:i for i,old in enumerate(views)}
    compact=bytearray()
    for i in views:
        v=doc["bufferViews"][i];old=v.get("byteOffset",0)
        while len(compact)%4: compact.append(0)
        v["byteOffset"]=len(compact);compact.extend(binary[old:old+v["byteLength"]])
    for a in doc["accessors"]: a["bufferView"]=remap[a["bufferView"]]
    for image in doc.get("images",[]):
        if "bufferView" in image: image["bufferView"]=remap[image["bufferView"]]
    doc["bufferViews"]=[doc["bufferViews"][i] for i in views]
    doc.setdefault("extras",{})["ostad_hardware_v1"]=True
    while len(compact)%4:compact.append(0)
    doc["buffers"][0]["byteLength"]=len(compact)
    j=json.dumps(doc,separators=(",",":")).encode();j+=b" "*((-len(j))%4)
    glb=struct.pack("<4sII",b"glTF",2,28+len(j)+len(compact))+struct.pack("<I4s",len(j),b"JSON")+j+struct.pack("<I4s",len(compact),b"BIN\0")+compact
    print(path.name, len(added_indices)//3, "triangles added;", len(glb)-len(raw),"bytes")
    path.write_bytes(glb)


if __name__=="__main__":
    # Use existing, license-attributed converted meshes, never the rejected mod pack.
    for name,bottom,top in [("local_bus",1.37,1.98),("dhaka_bus",1.25,2.03),("highway_bus",1.35,2.13),("scania",1.42,2.23)]:
        refine(ROOT/"assets/traffic"/(name+".glb"),bottom,top)
