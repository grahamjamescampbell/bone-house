shader_type canvas_item;

// Two layers of drifting noise over a solid colour. Each layer only uses the noise's
// brightness (red channel), so the noise texture's own colours can never leak in.

group_uniforms layer_1;
uniform sampler2D noise_1 : filter_linear_mipmap, repeat_enable;
uniform vec2 speed_1 = vec2(0.01, -0.02);
uniform float scale_1 = 1.0;

group_uniforms layer_2;
uniform sampler2D noise_2 : filter_linear_mipmap, repeat_enable;
uniform vec2 speed_2 = vec2(-0.02, -0.015);
uniform float scale_2 = 1.6;

group_uniforms look;
uniform vec4 base_color : source_color = vec4(0.02, 0.02, 0.05, 1.0);
uniform vec4 mist_color : source_color = vec4(0.35, 0.45, 0.75, 1.0);
uniform float layer_mix : hint_range(0.0, 1.0) = 0.5;   // 0 = only layer 2, 1 = only layer 1
uniform float cutoff : hint_range(0.0, 1.0) = 0.35;     // noise below this is clear air
uniform float softness : hint_range(0.01, 1.0) = 0.45;  // how gradually mist thickens above it
uniform float strength : hint_range(0.0, 1.0) = 0.6;    // the thickest the mist ever gets
uniform vec2 aspect = vec2(1.78, 1.0);                  // width : height, so the noise isn't stretched

void fragment() {
	vec2 uv = UV * aspect;
	float n1 = texture(noise_1, uv * scale_1 + TIME * speed_1).r;
	float n2 = texture(noise_2, uv * scale_2 + TIME * speed_2).r;
	float density = mix(n2, n1, layer_mix);
	density = smoothstep(cutoff, cutoff + softness, density);
	COLOR = vec4(mix(base_color.rgb, mist_color.rgb, density * strength), 1.0);
}