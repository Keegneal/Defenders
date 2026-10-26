shader_type sky;

uniform sampler2D cloud_noise : repeat_enable, filter_linear_mipmap;
uniform vec3 night_color : source_color = vec3(0.014, 0.0015, 0.03);
uniform vec3 horizon_color : source_color = vec3(0.055, 0.018, 0.085);
uniform vec3 cloud_color : source_color = vec3(0.24, 0.008, 0.60);
uniform vec3 rift_color : source_color = vec3(0.38, 0.025, 0.85);
uniform float drift_speed : hint_range(0.0, 0.02, 0.0001) = 0.0015;
uniform float sky_brightness : hint_range(0.2, 4.0) = 1.1;
uniform float cloud_coverage : hint_range(0.2, 0.8) = 0.43;

void sky() {
	if (AT_CUBEMAP_PASS) {
		// The moving sky is a backdrop; lighting has its own muted color.
		COLOR = mix(night_color, horizon_color, 0.25);
	} else {
		vec2 uv = SKY_COORDS + vec2(TIME * drift_speed, 0.0);
		vec2 warp = vec2(texture(cloud_noise, uv * 2.0).r,
			texture(cloud_noise, uv * 2.0 + vec2(0.37, 0.19)).r);
		float broad = texture(cloud_noise, uv + (warp - 0.5) * 0.14).r;
		float fine = texture(cloud_noise, uv * 4.0 - vec2(TIME * drift_speed * 0.3, 0.0)).r;
		float density = mix(broad, fine, 0.18);
		float height = smoothstep(-0.08, 0.55, EYEDIR.y);
		vec3 base = mix(horizon_color, night_color, height);
		float cloud_mask = smoothstep(cloud_coverage - 0.10, cloud_coverage + 0.26, density);
		vec3 storm = mix(base, cloud_color, cloud_mask);
		float veins = smoothstep(0.56, 0.76, density);
		COLOR = (storm + rift_color * veins * 0.20) * sky_brightness;
	}
}
