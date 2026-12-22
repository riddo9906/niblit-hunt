shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float normal_strength : hint_range(0.0, 3.0) = 1.4;
uniform float detail_scale = 5.0;
uniform float detail_strength : hint_range(0.0, 2.0) = 0.5;
uniform float roughness : hint_range(0.0, 1.0) = 0.6;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform vec3 rim_color : source_color = vec3(0.72, 0.84, 0.96);
uniform float rim_power : hint_range(0.5, 8.0) = 2.6;
uniform float rim_strength = 0.28;
uniform vec3 emission : source_color = vec3(0.0);
uniform float emission_energy = 0.0;

void fragment() {
	vec4 base = texture(albedo_tex, UV);
	ALBEDO = base.rgb;
	vec3 n = texture(normal_tex, UV).rgb * 2.0 - 1.0;
	vec3 d = texture(detail_normal, UV * detail_scale).rgb * 2.0 - 1.0;
	n.xy += d.xy * detail_strength;
	NORMAL_MAP = normalize(n) * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	vec3 vn = normalize(NORMAL);
	vec3 vv = normalize(VIEW);
	float fresnel = pow(1.0 - clamp(dot(vn, vv), 0.0, 1.0), rim_power);
	EMISSION = emission * emission_energy + rim_color * fresnel * rim_strength;
}
