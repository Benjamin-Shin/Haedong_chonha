shader_type canvas_item;
// 강줄기: 상류는 가늘고 하류로 갈수록 넓어지는 띠. 가장자리는 먹선, 가운데는 물빛과 흐르는 물결.
// UV = (물길을 따라 잰 거리, 물길에 수직인 방향의 각도), COLOR = (폭/64, 어느 쪽 둑, 진하기)
// 폭은 화면 픽셀로 적혀 있어서 확대할 때 다시 만들지 않고 zoom만 바꾼다.

uniform float zoom = 1.0;       // 카메라 배율
uniform float width_scale = 1.0;
uniform vec4 bank : source_color = vec4(0.17, 0.19, 0.17, 1.0);
uniform vec4 water : source_color = vec4(0.25, 0.44, 0.49, 1.0);
uniform vec4 shine : source_color = vec4(0.47, 0.65, 0.69, 1.0);

varying float v_side;
varying float v_half;
varying float v_along;
varying float v_fade;

void vertex() {
	v_half = max(COLOR.r * 32.0 * width_scale, 0.7) + 1.5;
	v_side = (COLOR.g * 2.0 - 1.0) * v_half;
	v_along = UV.x;
	v_fade = COLOR.b;
	VERTEX += vec2(cos(UV.y), sin(UV.y)) * v_side / zoom;
}

void fragment() {
	float d = v_half - abs(v_side);             // 둑에서 잰 픽셀
	float a = smoothstep(0.0, 1.2, d);
	float ink = 1.0 - smoothstep(1.0, 2.4, d);
	float mid = smoothstep(1.0, max(v_half * 0.75, 2.0), d);
	vec3 col = mix(water.rgb, shine.rgb, mid * 0.38);
	// 물결: 넓은 강에서만, 물길을 따라 천천히 흘러내린다
	float along = v_along * zoom;
	float row = v_side / 5.0;
	float w = sin(along * 0.11 - TIME * 1.1 + floor(row) * 2.4) * sin(along * 0.037 + floor(row) * 1.7);
	float line = smoothstep(0.55, 0.8, w) * (1.0 - smoothstep(0.08, 0.26, abs(fract(row) - 0.5)));
	col = mix(col, vec3(0.80, 0.89, 0.88), line * 0.5 * smoothstep(5.0, 9.0, v_half) * mid);
	col = mix(col, bank.rgb, ink * 0.7);
	COLOR = vec4(col, a * v_fade);
}
