shader_type canvas_item;
// 시작 화면: 지도 위로 천천히 흐르는 안개와 어두운 가장자리. 가운데는 글자가 읽히도록 어둡게.
// art_mode: 배경 그림이 있을 때. 그림은 살리고 오른쪽 메뉴 자리만 어둡게 한다.
uniform bool art_mode = false;
float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) { v += a * noise(p); p = p * 2.0 + 3.1; a *= 0.5; }
	return v;
}
void fragment() {
	vec2 uv = SCREEN_UV;
	if (art_mode) {
		float m2 = smoothstep(0.4, 0.8, fbm(uv * vec2(3.0, 1.8) + vec2(TIME * 0.02, 0.0)));
		vec2 dd = uv - vec2(0.5);
		float vig = smoothstep(0.5, 1.0, length(dd * vec2(1.2, 1.0)));
		float a2 = vig * 0.55 + m2 * 0.04;
		COLOR = vec4(0.06, 0.04, 0.03, clamp(a2, 0.0, 0.92));
	} else {
	vec2 p = uv * vec2(3.0, 1.8);
	float m = fbm(p + vec2(TIME * 0.025, TIME * 0.008));
	m = smoothstep(0.35, 0.85, m);
	vec2 d = uv - vec2(0.5, 0.52);
	float center = 1.0 - smoothstep(0.0, 0.42, length(d * vec2(1.1, 1.6)));
	float edge = smoothstep(0.3, 0.9, length(d * vec2(1.3, 1.0)));
	vec3 col = mix(vec3(0.05, 0.035, 0.025), vec3(0.75, 0.70, 0.62), m * 0.25);
	float a = 0.45 + center * 0.35 + edge * 0.35 - m * 0.12;
	COLOR = vec4(col, clamp(a, 0.0, 0.92));
}
}
