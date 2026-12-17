from pathlib import Path
import re, json,subprocess
assets=Path('../../assets')
text="""#version 450
struct GzfPbr {
    vec3 base;
    vec3 normal;
    float rough;
    float metal;
    vec3 emission;
    float specular;
    float alpha;
};
layout(set=1,binding=3) uniform texture2D scan_base;
layout(set=1,binding=4) uniform texture2D scan_normal;
layout(set=1,binding=5) uniform texture2D scan_orm;
layout(set=1,binding=6) uniform sampler scan_sampler;
layout(set=1,binding=8) uniform texture2D second_base;
layout(set=1,binding=9) uniform texture2D second_normal;
layout(set=1,binding=10) uniform texture2D second_orm;
"""
zones=[(*z['center'], z['radius'],z['surface']) for z in json.loads(Path('../../data/processed/quest-neighborhoods.json').read_text())['zones'] if 'surface' in z]
text+='const vec4 neighborhood_zones[7]=vec4[7]('+','.join('vec4('+','.join(str(float(x)) for x in z)+')' for z in zones)+');\n'
for i,name in enumerate(['clean-city','neighborhood_facade','landmark','zdroj_glass','zdroj_granite','zdroj_spray','zdroj_water']):
    src=(assets/(name+'.gdshader')).read_text()
    src=re.sub('//[^\n]*','',src)
    src=re.sub(r'(?m)^\s*(shader_type |render_mode |varying |uniform )[^;]*;', '', src)
    src=re.sub(r'void vertex\(\)\s*\{[^}]*\}','',src)
    src=src.replace('MODEL_MATRIX[3].xz','anchor.xz').replace('VIEW_MATRIX','mat4(1.)')
    if i==0:src=src.replace('neighborhood_zone_count','7').replace('reference_materials','true').replace('neighborhood_ground','useGround').replace('neighborhood_gravel','useGround')
    for prefix in ['wall','asphalt','paving','roof','neighborhood','gravel']:
        binding='second' if prefix=='neighborhood' else 'scan'
        for old,new in [('rough','orm'),('color','base'),('normal','normal')]:
            src=re.sub(r'texture\('+prefix+'_'+old+r'\s*,',r'texture(sampler2D('+binding+'_'+new+',scan_sampler),',src)
    src=src.replace('textureGrad(facade_atlas,','textureGrad(sampler2D(second_base,scan_sampler),')
    src=re.sub(r'void fragment\(\)\s*\{', '''GzfPbr gzf_'''+str(i)+'''(vec3 world_p,vec3 world_n,vec2 UV,vec2 UV2,vec4 COLOR,vec3 anchor,int architecture,vec3 eye,bool useGround,float TIME){
    vec3 world_position=world_p;
    vec3 world_normal=world_n;
    vec3 VERTEX=world_p-eye;
    vec3 VIEW=normalize(-VERTEX);
    vec3 NORMAL=world_n;
    vec3 ALBEDO=COLOR.rgb;
    vec3 EMISSION=vec3(0.);
    float ALPHA=1., SPECULAR=0.5, METALLIC=0., ROUGHNESS=1.;
    bool has_atlas=(architecture==0||architecture==7||architecture==8||architecture==14||architecture==18);
    float phase=COLOR.r;
    vec3 pos=world_p-anchor;
    '''+('bool textured=architecture==0||architecture==1||architecture==2||architecture==4||architecture==5||architecture==6||architecture==18;' if i else ''),src)
    text+=src.rstrip()[:-1]+'''
    return GzfPbr(ALBEDO,NORMAL,ROUGHNESS,METALLIC,EMISSION,SPECULAR,ALPHA);
}
'''
text+='void main(){}\n'
import sys
out = Path('../../.tools/integra')
fragment = out / 'surface.frag'
fragment.write_text(text)
wgsl=subprocess.check_output([sys.argv[1],str(fragment)],text=True)
(out/'raw.wgsl').write_text(wgsl)
