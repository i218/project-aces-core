"""Build the cart atlas, native trailer definition and existing-store visuals."""
from pathlib import Path
import json,re,math,sys
from PIL import Image
sys.path.insert(0,str(Path(__file__).resolve().parent))
from cart_mesh_io import read,write_x

COMMON=Path(__file__).resolve().parents[1];MEDIA=COMMON.parent/'42/media'
SOURCE=COMMON/'source-ground-cart'
KEYS='AIM9L AIM9M AIM9X CATM9L AIM7F AIM120B AGM65B AGM65D AGM84 AGM88 AGM119 AGM154A AGM158 MK82 MK82AIR MK83 MK84 GBU12 GBU24 GBU31 GBU54 CBU87 CBU105 B617 B6112 LAU68'.split()

def build():
    source=json.loads((SOURCE/'manifest.json').read_text(encoding='utf8'))
    atlas=Image.new('RGBA',(2048,2048))
    for material,name in source['textures'].items():
        tx,ty=source['tiles'][material]
        im=Image.open(SOURCE/'textures'/name).convert('RGBA').resize((1024,1024),Image.Resampling.LANCZOS)
        atlas.paste(im,(tx*1024,ty*1024))
    atlas.save(MEDIA/'textures/Vehicles/VSC_AmmoCart.png')
    # No stock car paint, rust, lamps or damage masks over the authored cart atlas.
    Image.new('RGBA',(32,32),(17,19,23,255)).save(MEDIA/'textures/Vehicles/VSC_AmmoCart_mask.png')
    Image.new('RGBA',(32,32),(0,0,0,0)).save(MEDIA/'textures/Vehicles/VSC_AmmoCart_neutral.png')
    models=json.loads((SOURCE/'load-inputs/models.json').read_text(encoding='utf8'))
    root_y=source['origin'][1]
    model_text=['module Base {',' model VSC_AmmoCart { mesh = VSC_AmmoCart, shader = vehicle, static = true, invertX = false, scale = 1.0, }']
    for wheel in source['wheels']:
        name='VSC_AmmoCartWheel'+wheel['name']
        model_text.append(f' model {name} {{ mesh = {name}, texture = Vehicles/VSC_AmmoCart, static = true, invertX = false, scale = 1.0, }}')
    loads={}
    for key in KEYS:
        spec=models['VSC_F16ItemStore'+key]
        vertices,normals,uvs,faces=read(spec['mesh'])
        extent=[max(p[i] for p in vertices)-min(p[i] for p in vertices) for i in range(3)]
        if extent[0]>extent[2]:
            vertices=[(p[2],p[1],-p[0]) for p in vertices]
            normals=[(n[2],n[1],-n[0]) for n in normals]
        centre=[(min(p[i] for p in vertices)+max(p[i] for p in vertices))/2 for i in range(3)]
        vertices=[tuple(p[i]-centre[i] for i in range(3)) for p in vertices]
        name='VSC_AmmoCartLoad'+key
        write_x(name,vertices,normals,uvs,faces)
        model_text.append(f' model {name} {{ mesh = {name}, texture = {spec["texture"]}, static = true, invertX = false, scale = 1.0, }}')
        loads['Base.VSCF16Store'+key]={'model':key,'offsetY':round(.845-root_y-min(p[1] for p in vertices),6)}
    model_text.append('}')
    (MEDIA/'scripts/VSC_AmmoCartModels.txt').write_text('\n'.join(model_text)+'\n',encoding='utf8')
    lines=['module Base {',' vehicle TrailerVSCAmmo {',
           '  neverSpawnKey = true, mechanicType = 1, offRoadEfficiency = 0.8, seats = 0,',
           '  model { file = VSC_AmmoCart, scale = 1.0, offset = 0 0 0, }',
           '  skin { texture = Vehicles/VSC_AmmoCart, }','  textureMask = Vehicles/VSC_AmmoCart_mask,']
    for field in ('textureRust','textureLights','textureDamage1Overlay','textureDamage1Shell','textureDamage2Overlay','textureDamage2Shell'):
        lines.append(f'  {field} = Vehicles/VSC_AmmoCart_neutral,')
    lines.extend(['  mass = 280, engineForce = 0, engineQuality = 0, engineLoudness = 0, maxSpeed = 70,',
                  '  extents = 2.01 0.65 3.4, physicsChassisShape = 2.01 0.65 3.4,',
                  '  centerOfMassOffset = 0 0 0, shadowExtents = 2.01 4.8, shadowOffset = 0 0.74,',
                  '  useChassisPhysicsCollision = false,',
                  '  physics box { offset = 0 0.3 0, extents = 1.95 0.6 3.3, rotate = 0 0 0, }',
                  '  physics box { offset = 0 -0.16 2.1, extents = 0.15 0.18 1.8, rotate = 0 0 0, }',
                  '  brakingForce = 1, stoppingMovementForce = 2, rollInfluence = 0.1,',
                  '  steeringIncrement = 0.02, steeringClamp = 0.3,',
                  '  suspensionStiffness = 45, suspensionCompression = 3.5, suspensionDamping = 4,',
                  '  suspensionRestLength = 0.05, maxSuspensionTravelCm = 5, wheelFriction = 2,',
                  '  frontEndHealth = 200, rearEndHealth = 200,'])
    for wheel in source['wheels']:
        name=wheel['name'];x,y,z=wheel['centre']
        # Native wheel transforms negate script X; exported meshes retain their handedness.
        lines.append(f'  wheel {name} {{ front = false, offset = {-x:.7f} 0 {z:.7f}, radius = {wheel["radius"]:.7f}, width = {wheel["width"]:.7f}, }}')
        lines.append(f'  area Tire{name} {{ xywh = {-x*1.35:.5f} {z:.5f} 0.65 0.75, }}')
        for template in ('Tire','Suspension','Brake'):
            part=('Brake' if template=='Brake' else template)+name
            lines.append(f'  template = {template}/part/{part},')
        lines.append(f'  part Tire{name} {{ model InflatedTirePlusWheel {{ file = VSC_AmmoCartWheel{name}, scale = 1.0, }} }}')
    for slot,x in (('A',-.49),('B',.49)):
        lines.append(f'  area AmmoCart{slot} {{ xywh = {(-1.2 if x<0 else 1.2)} 0 1.1 3.7, }}')
        lines.extend([f'  part AmmoCart{slot} {{ category = other, area = AmmoCart{slot}, mechanicRequireKey = false,',
                      '   container { capacity = 1000, conditionAffectsCapacity = false, test = VSC.GroundCart.access, }',
                      '   lua { create = VSC.GroundCart.init, init = VSC.GroundCart.init, update = VSC.GroundCart.init, }'])
        for kind,spec in loads.items():
            lines.append(f'   model {spec["model"]} {{ file = VSC_AmmoCartLoad{spec["model"]}, offset = {x} {spec["offsetY"]} 0, scale = 1.0, }}')
        lines.append('  }')
    lines.extend(['  attachment trailer { offset = 0 -0.299 3.035, rotate = 0 0 0, canAttach = trailer, updateconstraint = false, }',' }','}'])
    (MEDIA/'scripts/VSC_AmmoCart.txt').write_text('\n'.join(lines)+'\n',encoding='utf8')
    print('PASS cart atlas, four physical/render wheels, two single-item holds and',len(loads),'payload types')

if __name__=='__main__':build()
