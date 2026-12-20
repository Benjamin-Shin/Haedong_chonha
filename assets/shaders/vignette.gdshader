shader_type canvas_item;
// 화면 가장자리를 어둡게 하고 아주 옅은 낟알을 얹는다.
uniform float strength = 0.55;

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 d = uv - vec2(0.5);
	d.x *= 1.3;
	float v = smoothstep(0.35, 0.95, length(d));
	float grain = (hash(floor(FRAGCOORD.xy)) - 0.5) * 0.035;
	COLOR = vec4(0.04, 0.025, 0.015, v * strength + grain * 0.5 + 0.02);
}
