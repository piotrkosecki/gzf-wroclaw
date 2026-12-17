@vertex fn vs_textured(raw:TexturedIn)->MeshOut{
    let v=textured_in(raw);
    var out:MeshOut;
    let mat=mat4x4f(v.m0,v.m1,v.m2,v.m3);
    var world=(mat * vec4f(v.position,1.)).xyz;
    if v.params.z==52. {
        world.y=4.24+(world.y-4.24)*(0.92+0.08*sin(scene.wind.z*2.+v.color.r*30.));
    }
    out.world=world;
    out.clip=view.view_proj*vec4f(world,1.);
    out.normal=normalize(mat3x3f(v.m0.xyz,v.m1.xyz,v.m2.xyz)*v.normal);
    out.color=v.color;
    out.material=vec2f(v.tint.a,v.occlusion_sway.x);
    out.thin=v.occlusion_sway.y;
    out.params=v.params;
    out.anchor=v.m3.xyz;
    return out;
}
@vertex fn vs_textured_shadow(raw:TexturedIn)->@builtin(position) vec4f{
    let v=textured_in(raw);
    if v.tint.r<0.5 || v.params.z==52. {return vec4f(0.,0.,-1.,1.);}
    return view.view_proj*mat4x4f(v.m0,v.m1,v.m2,v.m3)*vec4f(v.position,1.);
}
