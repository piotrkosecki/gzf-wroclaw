shader_type spatial;
varying vec3 pos;
void vertex(){pos=VERTEX;}
void fragment(){
 float grain=fract(sin(dot(floor(pos*110.0),vec3(12.9898,78.233,37.719)))*43758.5453);
 ALBEDO=mix(vec3(.22,.23,.23),vec3(.54,.55,.53),grain);
 ROUGHNESS=.76;
}
