shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D asphalt_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D roof_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool reference_materials = true;
uniform bool neighborhood_ground = false;
uniform sampler2D neighborhood_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D neighborhood_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D neighborhood_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 neighborhood_zones[7];
uniform int neighborhood_zone_count=0;
uniform bool neighborhood_gravel=false;
uniform sampler2D gravel_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 world_position;
varying vec3 world_normal;
void vertex() {
    world_position=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    world_normal=normalize(mat3(MODEL_MATRIX)*NORMAL);
}
void fragment() {
    int kind=int(floor(UV.x*8.0));
    int variant=int(floor(UV.y*16.0));
    float variation=float(variant)/15.0;
    vec3 color=vec3(.48,.47,.42);
    vec3 bump=vec3(0.0,0.0,1.0);
    bool textured=false;
    ROUGHNESS=.9;
    if(kind==1) color=vec3(.28,.38,.23);
    if(kind==2) color=vec3(.19,.205,.215);
    if(kind==3) color=vec3(.57,.55,.50);
    if(kind==4) color=mix(vec3(.67,.62,.52),vec3(.84,.79,.69),variation);
    if(kind==5) color=mix(vec3(.36,.24,.19),vec3(.46,.37,.31),variation);
    if(kind==6) {color=vec3(.12,.27,.29);ROUGHNESS=.3;}
    if(kind==7) {color=vec3(.35,.36,.36);ROUGHNESS=.5;METALLIC=.5;
        if(variant==1) {color=vec3(.49,.49,.46);ROUGHNESS=.95;METALLIC=0.0;}
        if(variant==3) {color=vec3(.88,.87,.79);ROUGHNESS=.95;METALLIC=0.0;}
        if(variant==4) {color=vec3(.62,.62,.58);ROUGHNESS=.95;METALLIC=0.0;}
        if(variant==2) {color=vec3(.86,.87,.82);ROUGHNESS=.7;METALLIC=0.0;}
    }
    if(kind==7 && variant>=5) {
        METALLIC=0.0; ROUGHNESS=.85;
        if(variant==5) color=vec3(.31,.34,.36);
        if(variant==6) {
            color=vec3(.66,.69,.68);
            float band=mod(world_position.y-4.24,4.4);
            if(band>.65 && band<1.25) color=vec3(.13,.32,.42);
        }
        if(variant==7) {
            color=vec3(.68,.7,.68);
            float band=mod(world_position.y-4.24,4.4);
            if(band<1.3) color=mix(vec3(.12),vec3(.92,.66,.12),step(.5,fract((world_position.x+world_position.z+world_position.y)*1.5)));
        }
        if(variant==8) {color=vec3(.8,.91,1.0); EMISSION=color*2.0;}
        if(variant==9) color=vec3(.96,.72,.22);
        if(variant==10) {color=vec3(.13,.23,.28);ROUGHNESS=.28;}
        if(variant==11) color=vec3(.87,.86,.80);
        if(variant==12) color=vec3(.67,.27,.075);
        if(variant==13) {
            color=vec3(.28,.30,.29);
            vec2 roof_grid=world_position.xz*vec2(3.0,4.5);
            color*=.85+.15*step(.09,min(fract(roof_grid.x),fract(roof_grid.y)));
        }
        if(variant==14) color=vec3(.19,.205,.215);
        // Soft baked ambient approximation keeps rooms readable without loading
        // hundreds of shadow-casting lights or introducing displacement.
        if(variant!=8 && variant<10) EMISSION=color*.18;
    }
    // Coordinates use metres of the world, independent of tile, UV seam or LOD.
    // Normal maps change lighting only: no displacement and no physical bumps.
    vec2 p=vec2(world_position.x,-world_position.z);
    float range_to_eye=length(VERTEX);
    if(reference_materials && range_to_eye<285.0 && world_normal.y>.2) {
        if(kind==7 && variant==5) {
            p/=3.0;
            color=mix(vec3(.31,.34,.36),texture(asphalt_color,p).rgb*1.2,.25);
            bump=texture(asphalt_normal,p).xyz*2.0-1.0;
            ROUGHNESS=max(.7,texture(asphalt_rough,p).r);textured=true;
        }
        if(kind==2 || (kind==7 && variant==14)) {
            p/=3.0;
            color=texture(asphalt_color,p).rgb*.75;
            bump=texture(asphalt_normal,p).xyz*2.0-1.0;
            ROUGHNESS=max(.65,texture(asphalt_rough,p).r);textured=true;
        }
        if(kind==3) {
            p/=2.0;
            color=texture(paving_color,p).rgb;
            bump=texture(paving_normal,p).xyz*2.0-1.0;
            ROUGHNESS=max(.65,texture(paving_rough,p).r);textured=true;
        }
        if(kind==5) {
            p/=1.5;
            color=texture(roof_color,p).rgb*mix(vec3(.85,.65,.5),vec3(1.0,.9,.75),variation);
            bump=texture(roof_normal,p).xyz*2.0-1.0;
            ROUGHNESS=max(.65,texture(roof_rough,p).r);textured=true;
        }
    }
    if(reference_materials && range_to_eye<250.0 && neighborhood_ground && world_normal.y>.8 && world_position.y>4.2 && world_position.y<4.65 && (kind==0 || kind==1 || kind==3)) {
        float influence=0.0;float surface=0.0;
        for(int i=0;i<7;i++){
            if(i>=neighborhood_zone_count)break;
            vec4 zone=neighborhood_zones[i];
            float weight=1.0-smoothstep(zone.z-30.0,zone.z,length(world_position.xz-zone.xy));
            if(weight>influence){influence=weight;surface=zone.w;}
        }
        vec2 uv=world_position.xz/2.4;
        if(kind==3 && surface>.5){
            vec3 stone=texture(neighborhood_color,uv).rgb*1.25;
            color=mix(color,stone,influence);
            bump=mix(bump,texture(neighborhood_normal,uv).xyz*2.0-1.0,influence*.65);
            ROUGHNESS=mix(ROUGHNESS,max(.65,texture(neighborhood_rough,uv).r),influence);textured=true;
        }
        if(kind==0 && neighborhood_gravel){
            // Flat fine-grained aggregate in open courtyards; never displacement.
            vec3 grain=texture(gravel_color,world_position.xz/2.0).rgb;
            color=mix(color,grain,influence);
            bump=mix(bump,texture(neighborhood_normal,world_position.xz/2.0).xyz*2.0-1.0,influence*.4);
            ROUGHNESS=.95;textured=true;
        }
        if(kind==1){
            float grain=texture(neighborhood_rough,uv*3.0).r;
            color=mix(color,vec3(.20,.29,.105)*(.75+grain*.5),influence*.75);
        }
    }
    if(textured) {
        vec3 n=normalize(world_normal);
        vec3 t=normalize(vec3(1.0,-n.x/max(.2,n.y),0.0));
        vec3 b=normalize(cross(n,t));
        bump.xy*=.3;
        bump.z=sqrt(max(.001,1.0-dot(bump.xy,bump.xy)));
        NORMAL=normalize((VIEW_MATRIX*vec4(t*bump.x+b*bump.y+n*bump.z,0.0)).xyz);
    }
    // Piłsudskiego tram slabs, trees and lamp posts share the clean tile.
    if(kind==7 && variant==15){
        vec2 slab=fract(world_position.xz/2.5);
        color=vec3(.269,.257,.244)*(.82+.18*smoothstep(.0,.015,min(slab.x,slab.y)));
    }
    if(kind==0 && variant==15)color=vec3(.102,.063,.032);
    if(kind==1 && variant>=11){
        color=mix(vec3(.045,.109,.024),vec3(.157,.261,.052),float(variant-11)*.25);
        color*=.72+.38*smoothstep(6.6,11.,world_position.y);
    }
    ALBEDO=color;
}
