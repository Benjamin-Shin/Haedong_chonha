shader_type canvas_item;
// 미니맵 바탕: 큰 지도가 쓰는 육지 마스크(TEXTURE)와 세력 영역(territory)을 작게 줄여 그린다.
// 열 배 넘게 줄이므로 한 점마다 4x4로 나눠 읽어 평균을 낸다.

uniform sampler2D territory : filter_linear, repeat_disable;
uniform vec4 sea : source_color = vec4(0.12, 0.24, 0.31, 1.0);
uniform vec4 paper : source_color = vec4(0.84, 0.77, 0.62, 1.0);

void fragment() {
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	float land = 0.0;
	vec4 terr = vec4(0.0);
	for (int i = 0; i < 4; i++) {
		for (int k = 0; k < 4; k++) {
			vec2 uv = UV + dx * (float(i) * 0.25 - 0.375) + dy * (float(k) * 0.25 - 0.375);
			vec4 t = texture(territory, uv);
			land += texture(TEXTURE, uv).a;
			terr += vec4(t.rgb * t.a, t.a);
		}
	}
	land /= 16.0;
	terr /= 16.0;
	vec3 tint = terr.rgb / max(terr.a, 0.001);
	vec3 ground = mix(paper.rgb, tint, terr.a * 0.72);
	COLOR = vec4(mix(sea.rgb, ground, land), 1.0);
}
