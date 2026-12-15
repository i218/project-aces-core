"""Blender background export of the edited Tiltow cart; no topology changes.

Usage: blender -b edited.blend -P export_ground_cart.py
Then run build_ground_cart.py using the project's ordinary Python environment.
"""
from pathlib import Path
import bpy, json, hashlib
from mathutils import Vector

COMMON=Path(__file__).resolve().parents[1]
MEDIA=COMMON.parent/'42/media'
SOURCE=COMMON/'source-ground-cart'
SOURCE.mkdir(exist_ok=True)
TEXTURES=SOURCE/'textures';TEXTURES.mkdir(exist_ok=True)
if bpy.context.object and bpy.context.object.mode!='OBJECT':bpy.ops.object.mode_set(mode='OBJECT')
objects=[o for o in bpy.context.scene.objects if o.type=='MESH' and o.visible_get()]
assert len(objects)==6
for obj in objects:
    bpy.ops.object.select_all(action='DESELECT');obj.select_set(True)
    bpy.context.view_layer.objects.active=obj
    for mod in list(obj.modifiers):bpy.ops.object.modifier_apply(modifier=mod.name)
wheels=next(o for o in objects if o.name=='Колёса')
mesh=wheels.data
adj=[set() for v in mesh.vertices]
for edge in mesh.edges:
    a,b=edge.vertices;adj[a].add(b);adj[b].add(a)
unseen=set(range(len(mesh.vertices)));components=[]
while unseen:
    seed=unseen.pop();part={seed};todo=[seed]
    while todo:
        for v in adj[todo.pop()]:
            if v in unseen:unseen.remove(v);part.add(v);todo.append(v)
    components.append(part)
assert len(components)==4, len(components)
centres=[]
for part in components:
    pts=[wheels.matrix_world@mesh.vertices[i].co for i in part]
    centres.append(Vector([(min(p[i] for p in pts)+max(p[i] for p in pts))/2 for i in range(3)]))
origin_x=sum(c.x for c in centres)/4
origin_y=sum(c.z for c in centres)/4

def game(p):return (p.y,p.z-origin_y,p.x-origin_x)
def direction(n):return (n.y,n.z,n.x)
tiles={'P1':(0,0),'P2':(1,0),'P3':(0,1),'Material_#42':(1,1)}

def extract(obj,ids=None,centre=None):
    mesh=obj.data;mesh.calc_loop_triangles();uv=mesh.uv_layers.active.data
    nm=obj.matrix_world.to_3x3().inverted().transposed()
    vv=[];nn=[];uu=[];ff=[];lookup={}
    for tri in mesh.loop_triangles:
        if ids is not None and not all(i in ids for i in tri.vertices):continue
        tx,ty=tiles[obj.data.materials[tri.material_index].name]
        row=[]
        for index in tri.loops:
            loop=mesh.loops[index]
            p=Vector(game(obj.matrix_world@mesh.vertices[loop.vertex_index].co))
            if centre is not None:p-=centre
            normal=direction((nm@mesh.corner_normals[index].vector).normalized())
            u,v=uv[index].uv
            assert -.001<=u<=1.001 and -.001<=v<=1.001,(obj.name,u,v)
            tex=((max(0,min(1,u))+.0+tx)/2,(1-max(0,min(1,v))+ty)/2)
            key=tuple(round(x,7) for x in (*p,*normal,*tex))
            if key not in lookup:
                lookup[key]=len(vv);vv.append(tuple(p));nn.append(normal);uu.append(tex)
            row.append(lookup[key])
        ff.append(tuple(row))
    return vv,nn,uu,ff

def write_x(name,vertices,normals,uvs,faces):
    def rows(values):return ',\n'.join(';'.join(f'{v:.7f}' if isinstance(v,float) else str(v) for v in row)+';' for row in values)+';\n'
    face_rows=rows([(3,*face) for face in faces])
    text=f'xof 0303txt 0032\nMesh {name} {{\n{len(vertices)};\n'+rows(vertices)+f'{len(faces)};\n'+face_rows
    text+=f'MeshNormals {{\n{len(normals)};\n'+rows(normals)+f'{len(faces)};\n'+face_rows+'}\n'
    text+=f'MeshTextureCoords {{\n{len(uvs)};\n'+rows(uvs)+'}\n}\n'
    out=MEDIA/'models_X';out.mkdir(exist_ok=True)
    (out/(name+'.x')).write_text(text,encoding='ascii')

body=[[],[],[],[]]
for obj in objects:
    if obj==wheels:continue
    v,n,u,f=extract(obj);offset=len(body[0])
    body[0].extend(v);body[1].extend(n);body[2].extend(u);body[3].extend(tuple(i+offset for i in tri) for tri in f)
write_x('VSC_AmmoCart',*body)
wheel_info=[]
for part,world in zip(components,centres):
    centre=Vector(game(world));name=('Front' if centre.z>0 else 'Rear')+('Left' if centre.x<0 else 'Right')
    v,n,u,f=extract(wheels,part,centre)
    write_x('VSC_AmmoCartWheel'+name,v,n,u,f)
    wheel_info.append({'name':name,'centre':list(centre),'radius':max(p[1] for p in v),'width':max(p[0] for p in v)-min(p[0] for p in v),'triangles':len(f)})
sources={}
for material in bpy.data.materials:
    if material.name not in tiles:continue
    node=next(n for n in material.node_tree.nodes if n.type=='BSDF_PRINCIPLED')
    image=node.inputs['Base Color'].links[0].from_node.image
    sources[material.name]=image.name+'.png'
for image in bpy.data.images:
    if image.packed_file:
        name=image.name if image.name.lower().endswith('.png') else image.name+'.png'
        (TEXTURES/name).write_bytes(image.packed_file.data)
        image.filepath='//textures/'+name
        for packed in image.packed_files:packed.filepath=image.filepath
for material,name in list(sources.items()):
    if name.endswith('.png.png'):sources[material]=name[:-4]
manifest={'author':'Tiltow','license':'CC-BY-4.0','url':'https://sketchfab.com/3d-models/agm-88-harm-transport-cart-2c60dcae416e4af1a3d69914ff72a198',
          'origin':[origin_x,origin_y],'textures':sources,'tiles':tiles,'wheels':wheel_info,
          'body_triangles':len(body[3]),'body_bounds':[[min(p[i] for p in body[0]),max(p[i] for p in body[0])] for i in range(3)],
          'changes':'User removed ordnance, split and named objects, adjusted sharp edges. Mesh simplification and diffuse AO by project contributors. Modifiers applied before export.'}
(SOURCE/'manifest.json').write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf8')
scene=bpy.context.scene;scene.render.filepath='//preview.png'
bpy.context.preferences.filepaths.save_version=0
for text in bpy.data.texts:text.filepath=''
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=str(SOURCE/'AmmoCart.blend'),relative_remap=False)
print('CART_EXPORT',json.dumps(manifest,ensure_ascii=False))
