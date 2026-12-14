shader_type spatial;
render_mode blend_mix,depth_prepass_alpha,cull_disabled;
varying vec3 pos;
void vertex(){pos=VERTEX;}
void fragment(){
 float ripple=sin(pos.z*12.0+TIME*2.3)*sin(pos.x*24.0-TIME*1.8);
 ALBEDO=vec3(.12,.30,.31)+vec3(ripple*.025);ROUGHNESS=.16;SPECULAR=.85;ALPHA=.82;
 NORMAL=normalize(NORMAL+vec3(cos(pos.x*24.0-TIME*1.8)*.07,0.0,cos(pos.z*12.0+TIME*2.3)*.06));
}
