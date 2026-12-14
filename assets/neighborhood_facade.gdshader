shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D wall_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wall_rough : filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool textured = false;
uniform int architecture = 0;
varying vec3 world_p;
varying vec3 world_n;
float rnd(vec2 p) {return fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);}
float rectangle(vec2 p, vec2 lo, vec2 hi) {
    vec2 aa=max(fwidth(p),vec2(.001));
    vec2 a=smoothstep(lo-aa,lo+aa,p)*(1.0-smoothstep(hi-aa,hi+aa,p));
    return a.x*a.y;
}
void vertex(){world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;world_n=normalize(mat3(MODEL_MATRIX)*NORMAL);}
void fragment(){
    vec2 metric=UV;
    vec2 pitch=max(UV2,vec2(.2));
    // Quantize the interpolated ID before hashing: tiny interpolation errors
    // must never turn curtains into per-pixel noise or shimmer during movement.
    float seed=round(COLOR.a*997.0);
    vec3 tint=COLOR.rgb;
    vec2 material_uv=metric/(architecture==6?2.0:1.5);
    vec3 bump=vec3(0,0,1);
    vec3 color=tint;
    float rough=.88;
    if(textured){
        vec3 photograph=texture(wall_color,material_uv).rgb;
        float grain=dot(photograph,vec3(.299,.587,.114));
        color*=clamp(.65+grain*1.0,.7,1.12);
        if(architecture==6)color=photograph;
        bump=texture(wall_normal,material_uv).xyz*2.0-1.0;
        bump.xy*=.23;
        // BC5/RGTC stores X/Y only. Reconstruct Z instead of reading the
        // unused blue channel, which otherwise flips the plaster lighting.
        bump.z=sqrt(max(.001,1.0-dot(bump.xy,bump.xy)));
        rough=max(.66,texture(wall_rough,material_uv).r);
    }
    if(architecture==2){
        float course=fract(metric.y/3.1);
        color*=.8+.2*smoothstep(.0,.09,course);
        color=mix(color,vec3(.22,.37,.42),.55*step(.965,fract(metric.x/(pitch.x*4.0))));
    }
    float floor_offset=architecture==2?6.2:0.0;
    vec2 grid=vec2(metric.x/pitch.x,(metric.y-floor_offset)/pitch.y);
    vec2 cell=fract(grid);
    vec2 cell_id=floor(grid);
    float r=rnd(cell_id+vec2(seed,seed*.13));
    float window=0.0;
    float frame=0.0;
    float sill=0.0;
    float trim=0.0;
    float glass=0.0;
    vec3 frame_color=vec3(.68,.68,.62);
    // Old-town plaster, stone bands and individually recessed sash windows.
    if(architecture==0 || architecture==6){
        trim=1.0-smoothstep(.025,.055,min(cell.y,1.0-cell.y));
        frame=rectangle(cell,vec2(.20,.19),vec2(.80,.85));
        window=rectangle(cell,vec2(.245,.235),vec2(.755,.80));
        sill=rectangle(cell,vec2(.16,.14),vec2(.84,.20));
        float rustication=1.0-smoothstep(.008,.018,abs(fract(metric.y/.43)-.5));
        color*=1.0-rustication*.11*(1.0-step(3.3,metric.y));
    }
    if(architecture==1 || architecture==2){
        frame=rectangle(cell,vec2(.14,.24),vec2(.86,.80));
        window=rectangle(cell,vec2(.18,.28),vec2(.82,.76));
        sill=rectangle(cell,vec2(.12,.20),vec2(.88,.245));
        if(architecture==1 && mod(cell_id.x+floor(seed),4.0)<1.0 && metric.y>2.7)
            color=mix(color,vec3(.26,.29,.28),rectangle(cell,vec2(.06,0),vec2(.94,.24))*.65);
        if(architecture==2){
            // Pale ribbed siding, yellow lower storeys, red ground-floor frames.
            color*=.94+.06*smoothstep(.08,.28,fract(metric.x*9.0));
            if(metric.y<6.2){
                // Renovated T-17 and T-22 have a pale podium.
                bool light=tint.r>.68 && tint.b>tint.r;
                color=(light?vec3(.69,.67,.61):vec3(.57,.44,.20))*(.9+.1*sin(metric.x*.17));
                cell=fract(vec2(metric.x/2.0,metric.y/3.1));
                frame=rectangle(cell,vec2(.04,.18),vec2(.96,.80));
                window=rectangle(cell,vec2(.10,.24),vec2(.90,.74));
                frame_color=light?vec3(.23,.22,.21):vec3(.32,.075,.055);
                if(metric.y<2.6 && tint.r>tint.b && tint.r>.81){
                    // Loose painted waves along the plinth of T-15.
                    float wave=sin(metric.x*.9+metric.y*1.65)+cos(metric.x*1.3-metric.y*2.7);
                    color=mix(vec3(.71,.21,.045),vec3(.04,.18,.24),smoothstep(.2,.3,wave));
                    if(abs(wave)<.13)color=vec3(.92,.56,.11);
                    frame=0.0;window=0.0;sill=0.0;
                }
            }
        }
    }
    if(architecture==4 || architecture==5){
        vec2 panel=fract(metric/vec2(2.5,.65));
        color*=.83+.17*smoothstep(.008,.035,min(panel.x,panel.y));
        frame=rectangle(cell,vec2(.09,.17),vec2(.91,.86));
        window=rectangle(cell,vec2(.14,.22),vec2(.86,.81));
        sill=rectangle(cell,vec2(.06,.12),vec2(.94,.17));
        if(architecture==4 && metric.y>7.0){frame=0.0;window=0.0;sill=0.0;}
        trim=rectangle(cell,vec2(0,.01),vec2(1,.055));
        frame_color=architecture==5?vec3(.16,.18,.17):vec3(.34,.35,.30);
    }
    if(architecture==3){
        vec2 glazing=fract(metric/vec2(1.5,3.9));
        frame=1.0;
        window=rectangle(glazing,vec2(.035,.018),vec2(.965,.91));
        frame_color=vec3(.23,.28,.28);
        cell=glazing;
    }
    // Wide commercial glazing at ground level; recessed opaque interiors,
    // never a photographed pedestrian, car or false doorway through collision.
    if(architecture==0 && metric.y<3.1){
        frame=rectangle(cell,vec2(.10,.07),vec2(.90,.86));
        window=rectangle(cell,vec2(.15,.12),vec2(.85,.81));
        frame_color=mix(vec3(.16,.12,.085),vec3(.10,.17,.16),step(.5,r));
        sill=0.0;
    }
    color=mix(color,tint*1.14,trim*.7);
    color=mix(color,tint*.62,sill);
    color=mix(color,frame_color,frame);
    float divider=1.0-rectangle(vec2(abs(cell.x-.5),abs(cell.y-.61)),vec2(.012,.012),vec2(2.0,2.0));
    if(architecture==2)divider=max(divider,1.0-smoothstep(.009,.018,min(abs(cell.x-.34),abs(cell.x-.66))));
    if(architecture==3)divider=0.0;
    glass=window*(1.0-divider);
    float curtains=(architecture==3?0.0:step(.38,r)*smoothstep(.1,.24,abs(cell.x-.5)));
    vec3 glazing=mix(vec3(.035,.065,.082),vec3(.16,.24,.28),.25+.55*cell.y+.2*r);
    float reflection=.5+.5*sin(world_p.x*.009+world_p.z*.012+world_p.y*.037+sin(world_p.y*.023));
    if(architecture==3){
        // Tower curtain wall with continuous floor bands and vertical fins.
        float sky=clamp(.24+world_p.y*.0026+world_n.y*.35,0.0,1.0);
        float light=sin(world_n.x*4.7+world_n.z*3.4+world_p.y*.022)*.15;
        glazing=mix(vec3(.036,.105,.127),vec3(.39,.58,.66),sky+light+reflection*.11)*(.88+r*.18);
        glazing*=mix(.53,1.0,smoothstep(.15,.21,cell.y));
        if(mod(floor(metric.y/3.9),13.0)<1.0)glazing*=.64;
        frame_color=vec3(.35,.43,.43);
    }
    glazing=mix(glazing,vec3(.38,.34,.24)*(.7+.3*r),curtains*.75);
    color=mix(color,glazing,glass);
    rough=mix(rough,architecture==3?.19:.25,glass);
    METALLIC=glass*(architecture==3?.55:.25);
    bump=mix(bump,vec3(0,0,1),frame);
    vec3 n=normalize(world_n);vec3 tangent=normalize(vec3(-n.z,0,n.x));
    NORMAL=normalize((VIEW_MATRIX*vec4(tangent*bump.x+vec3(0,1,0)*bump.y+n*bump.z,0)).xyz);
    // Keep pale plaster below the linear renderer's clipping range in sun.
    // The photographed grain must remain visible on south-facing walls too.
    color*=mix(.65,1.0,glass);
    ALBEDO=color;
    EMISSION=color*(1.0-glass)*.025;
    ROUGHNESS=rough;
    SPECULAR=.45;
}
