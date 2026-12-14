shader_type spatial;
render_mode blend_mix,depth_prepass_alpha,cull_disabled;
void fragment(){
 float rivulet=pow(.5+.5*sin(UV.x*180.0+sin(UV.y*4.0-TIME*1.2)),12.0);
 float wet=.5+.5*sin(UV.y*11.0-TIME*2.5+UV.x*6.0);
 ALBEDO=mix(vec3(.30,.60,.56),vec3(.58,.79,.74),rivulet*.38+wet*.1);
 EMISSION=vec3(.025,.065,.055);
 METALLIC=.04;ROUGHNESS=.24;SPECULAR=.8;ALPHA=.64+rivulet*.18;
}
