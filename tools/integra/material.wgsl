@fragment
@diagnostic(off, derivative_uniformity)
fn fs_textured(in: MeshOut) -> @location(0) vec4<f32> {
    let eye=view.eye.xyz;
    let v=normalize(eye-in.world);
    let tag=i32(round(in.params.z));

    let rawNormal=normalize(in.normal);
    let geometric=select(rawNormal,-rawNormal, tag>=10 && tag<60 && dot(rawNormal,v)<0.);
    let uv=in.params.xy;
    let pitch=vec2f(in.material.y,in.thin);
    let rgba=vec4f(in.color,in.material.x);
    let style=tag-10;
    let world=in.world;
    let t=scene.wind.z;
    var m=GzfPbr(in.color,geometric,0.8,0.,vec3f(0.),0.5,1.);
    if tag<2 {
        m=gzf_0_(world,geometric,uv,pitch,rgba,in.anchor,style,eye,tag==1,t);
    }else if tag>=10 && tag<40 {
        if style>0 && style<7 {
            m=gzf_1_(world,geometric,uv,pitch,rgba,in.anchor,style,eye,false,t);
        }else{
            m=gzf_2_(world,geometric,uv,pitch,rgba,in.anchor,style,eye,false,t);
        }
    }else if tag==50 {
        m=gzf_3_(world,geometric,uv,pitch,rgba,in.anchor,style,eye,false,t);
    }else if tag==51{
        m=gzf_4_(world,geometric,uv,pitch,rgba,in.anchor,style,eye,false,t);
    }else if tag==52{
        m=gzf_5_(world,geometric,uv,pitch,rgba,in.anchor,style,eye,false,t);
    }else if tag==53{
        m=gzf_6_(world,geometric,uv,pitch,rgba,world-vec3f(pitch.x,0.,pitch.y),style,eye,false,t);
    }else if tag==60{
        m.metal=uv.x;
        m.rough=uv.y;
        m.alpha=pitch.x;
    }else if tag==80{
        return encode_hdr(apply_fog(in.color,world));
    }
    var cavity=1.;
    // Keep windows, signs and hand-painted ornament. Generate relief in metres on the solid parts.
    let fw=max(0.00001,length(fwidth(world)));
    let near=1.0-smoothstep(0.045,0.38,fw);
    let is_wall=abs(geometric.y)<0.28;
    let part=i32(round(-pitch.x));
    let rawkind=i32(floor(uv.x*8.0));
    let roof=tag<2 && rawkind==5;
    let generic=tag<2 && rawkind==4;
    let custom=tag>=10 && tag<40;
    let church=custom && pitch.x<0. && (part==1 || part==4 || part==5 || part==6 || part==7 || part==8);
    let brick=church || (custom && (style==6 || style==19 || style==20) && m.base.r>m.base.g*1.6);
    if near>0.001 && (roof || (is_wall && (generic || brick || (custom && m.rough>0.67 && pitch.x>0. && m.base.g>0.15)))) {
        let kind=select(select(PATTERN_PLASTER,PATTERN_MASONRY,brick),PATTERN_TILES,roof);
        let unit=select(select(0.56,0.25,brick),0.265,roof);
        let d=dress_world(kind,world,geometric,unit,0.28,fw);
        let strength=near*select(0.52,0.89,brick || roof);
        m.base*=mix(vec3f(1.),clamp(d.tone,vec3f(0.33),vec3f(1.55)),strength);
        m.normal=normalize(m.normal+strength*d.lean);
        m.rough=clamp(m.rough+strength*d.roughness,0.18,1.);
        cavity=mix(1.,d.occlusion,strength);
    }
    // Only the undecorated city shell receives generated window bays.
    if generic && is_wall && in.color.z>0.0 && fw<1.6 {
        let span=in.color.xy;
        let cell=floor(span);
        let bay=fract(span)-0.5;
        let filt=clamp(fw*0.19,0.008,0.16);
        let variant=floor(uv.y*16.);
        let tint=fract(variant*0.61803398875);
        let dist=abs(bay);
        let fade=1.-smoothstep(0.55,1.6,fw);
        let plaster=m.base*mix(vec3f(0.74,0.63,0.54),vec3f(0.75,0.84,0.95),tint);
        let granite=select(1.,0.74,span.y<0.24);
        let cornice=1.-smoothstep(0.002,0.031+filt,0.5-dist.y);
        let sill=1.-smoothstep(0.0,0.02+filt,abs(bay.y+0.29));
        let surround=max(dist.x-0.218,dist.y-0.285);
        let trim=1.-smoothstep(-filt,filt,surround);
        let inner=max(dist.x-0.183,dist.y-0.253);
        let frame=1.-smoothstep(-filt,filt,inner);
        let panel=smoothstep(0.002,0.016+filt,min(dist.x,abs(bay.y-0.085)));
        let glint=fract(sin(dot(cell+variant,vec2f(73.18,26.06)))*1437.37);
        let glass=mix(vec3f(0.047,0.06,0.067),vec3f(0.21,0.24,0.245),glint+0.22*bay.y);
        let cols=mix(plaster*granite*(1.-0.33*cornice),plaster*1.22,trim);
        let glazing=mix(vec3f(0.33,0.28,0.23),glass,panel);
        let detail=mix(cols,glazing,frame)+0.115*sill*(1.-smoothstep(0.19,0.24,dist.x));
        m.base=mix(m.base,detail,fade);
        m.rough=mix(m.rough,0.29,frame*fade);
        cavity*=1.-0.42*frame*fade;
    }
    let n=normalize(m.normal);
    let roughness=specular_aa(geometric,clamp(m.rough,0.04,1.0));
    var surface=base_surface(m.base,n,geometric,roughness,cavity);
    surface.metalness=m.metal;
    surface.emissive=m.emission;
    let lit=finish_weathered(surface,world,in.clip.xy,0.65,1.0);
    return vec4f(lit.rgb,m.alpha);
}
