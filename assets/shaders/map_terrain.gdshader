shader_type canvas_item;
// 지도 바탕: 육지 마스크(TEXTURE, 흰색=육지)와 세력 영역 텍스처(territory)로
// 바다 물빛·해안 물결·종이 질감·수채 채색·먹선 국경을 그린다.

uniform sampler2D territory : filter_linear, repeat_disable;
uniform vec2 texel = vec2(0.0004);
uniform vec4 sea_deep : source_color = vec4(0.09, 0.19, 0.25, 1.0);
uniform vec4 sea_shallow : source_color = vec4(0.25, 0.43, 0.47, 1.0);
uniform vec4 paper : source_color = vec4(0.88, 0.82, 0.68, 1.0);
uniform vec4 ink : source_color = vec4(0.15, 0.10, 0.06, 1.0);
uniform float tint_strength = 0.36;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

void fragment() {
	vec2 uv = UV;
	vec2 px = uv / texel;
	vec2 warp = (vec2(fbm(px * 0.02), fbm(px * 0.02 + 17.3)) - 0.5) * texel * 7.0;
	float L = 0.0;
	L += texture(TEXTURE, uv + warp).r * 0.36;
	L += texture(TEXTURE, uv + warp + vec2(texel.x, 0.0) * 1.5).r * 0.16;
	L += texture(TEXTURE, uv + warp - vec2(texel.x, 0.0) * 1.5).r * 0.16;
	L += texture(TEXTURE, uv + warp + vec2(0.0, texel.y) * 1.5).r * 0.16;
	L += texture(TEXTURE, uv + warp - vec2(0.0, texel.y) * 1.5).r * 0.16;

	// 해안 가까움: 두 반경에서 육지 비율을 평균
	float near = 0.0;
	for (int i = 0; i < 12; i++) {
		float a = float(i) * 0.5236;
		vec2 d = vec2(cos(a), sin(a));
		near += texture(TEXTURE, uv + d * texel * 12.0).r;
		near += texture(TEXTURE, uv + d * texel * 34.0).r;
	}
	near /= 24.0;

	// 바다
	float n = fbm(px * 0.008 + vec2(TIME * 0.015, TIME * 0.01));
	vec3 sea = mix(sea_deep.rgb, sea_shallow.rgb, smoothstep(0.0, 0.55, near));
	sea *= 0.90 + 0.16 * n;
	float band = smoothstep(0.03, 0.3, near) * (1.0 - smoothstep(0.42, 0.62, near));
	float waves = smoothstep(0.82, 1.0, sin(near * 55.0 - TIME * 0.9 + fbm(px * 0.025) * 7.0));
	sea = mix(sea, vec3(0.80, 0.87, 0.86), waves * band * 0.32);
	float foam = smoothstep(0.30, 0.48, L) * (1.0 - smoothstep(0.48, 0.5, L));
	sea = mix(sea, vec3(0.86, 0.90, 0.86), foam * 0.5);

	// 종이 질감과 음영
	float g = fbm(px * 0.012);
	float g2 = fbm(px * 0.11);
	float fiber = noise(vec2(px.x * 0.9, px.y * 0.07)) * noise(vec2(px.x * 0.07, px.y * 0.9));
	vec3 land = paper.rgb * (0.86 + 0.18 * g) * (0.93 + 0.10 * g2) * (0.97 + 0.06 * fiber);
	float h1 = fbm(px * 0.028);
	float h2 = fbm((px + vec2(2.5, 2.5)) * 0.028);
	land *= 1.0 + (h1 - h2) * 0.7;

	// 세력 영역: 물결진 국경, 수채 번짐, 먹선
	vec2 twarp = (vec2(fbm(px * 0.035 + 3.1), fbm(px * 0.035 + 8.7)) - 0.5) * texel * 12.0;
	vec4 T = texture(territory, uv + twarp);
	float lum = dot(T.rgb, vec3(0.3, 0.59, 0.11));
	vec3 pig = mix(vec3(lum), T.rgb, 0.7);   // 물감은 살짝 탁하게
	float edge = 0.0;
	float wide = 0.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.785;
		vec2 d = vec2(cos(a), sin(a));
		vec4 o = texture(territory, uv + twarp + d * texel * 3.0);
		edge += step(0.08, distance(o.rgb, T.rgb)) * step(0.5, o.a);
		vec4 o2 = texture(territory, uv + twarp + d * texel * 14.0);
		wide += step(0.08, distance(o2.rgb, T.rgb)) * step(0.5, o2.a);
	}
	edge /= 8.0;
	wide /= 8.0;
	float ta = T.a;
	// 물감 얼룩: 영역 안쪽은 옅게, 국경 쪽으로 갈수록 물감이 고여 진해진다
	float blot = 0.75 + 0.5 * fbm(px * 0.02 + T.rgb.xy * 10.0);
	vec3 wash = land * mix(vec3(1.0), pig * 1.3, tint_strength * blot);
	vec3 tinted = mix(land, wash, ta);
	tinted = mix(tinted, land * mix(vec3(1.0), pig * 1.1, 0.8), wide * 0.5 * ta);
	tinted = mix(tinted, ink.rgb, smoothstep(0.15, 0.5, edge) * 0.75 * ta);

	vec3 col = mix(sea, tinted, smoothstep(0.45, 0.55, L));
	float coast = 1.0 - smoothstep(0.0, 0.16, abs(L - 0.5));
	col = mix(col, ink.rgb, coast * 0.9);
	COLOR = vec4(col, 1.0);
}
