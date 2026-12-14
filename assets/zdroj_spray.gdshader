shader_type spatial;
render_mode blend_mix,cull_disabled,shadows_disabled;
varying float phase;
void vertex(){phase=COLOR.r;VERTEX.y*=.92+.08*sin(TIME*2.0+phase*30.0);}
void fragment(){
 float drops=.5+.5*sin(UV.y*100.0-TIME*25.0+phase*90.0);
 ALBEDO=vec3(.73,.86,.88);ROUGHNESS=.2;SPECULAR=.9;ALPHA=.3+.42*drops;
}
