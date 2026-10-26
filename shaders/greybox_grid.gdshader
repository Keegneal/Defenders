shader_type spatial;
uniform vec4 base_color : source_color = vec4(0.43,0.45,0.50,1.0);
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	vec2 cell = fract(world_position.xz / 2.0);
	vec2 distance_to_edge = min(cell,1.0-cell) * 2.0;
	float edge = 1.0-smoothstep(0.015,0.035,min(distance_to_edge.x,distance_to_edge.y));
	ALBEDO = mix(base_color.rgb,base_color.rgb*0.58,edge);
	ROUGHNESS = 0.95;
}
