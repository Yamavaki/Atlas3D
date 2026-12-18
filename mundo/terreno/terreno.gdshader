// Terreno pintado em camadas (como no Photoshop): a primeira cobre tudo; cada uma de cima cobre as de
// baixo onde a máscara dela (cor do vértice r,g,b,a e UV2 x,y) está pintada. Cada camada tem duas cores
// misturadas por ruído (cara pintada à mão, sem textura): funciona no Compatibility e pesa pouco.
shader_type spatial;
render_mode cull_back;

uniform int n_camadas = 1;
uniform vec3 cores[7];
uniform vec3 cores2[7];
uniform sampler2D ruido : hint_default_white, repeat_enable, filter_linear_mipmap;
// grade do jogo desenhada no próprio terreno (segue o relevo); quem liga é a GradeVisivel do editor
uniform float grade_ligada = 0.0;
uniform float grade_lado = 1.5;
uniform vec2 grade_origem = vec2(0.0);
uniform vec4 grade_cor : source_color = vec4(1.0, 1.0, 1.0, 0.28);
uniform vec2 grade_centro = vec2(0.0);
uniform float grade_raio = 60.0;

varying vec3 mundo;
varying vec2 m56;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	m56 = UV2;
}

vec3 cor_da(int k, vec2 p, float n) {
	return mix(cores[k], cores2[k], smoothstep(0.35, 0.68, n));
}

void fragment() {
	vec2 p = mundo.xz;
	float n = texture(ruido, p * 0.09).r * 0.6 + texture(ruido, p * 0.37).r * 0.4;
	float quebra = texture(ruido, p * 0.71 + vec2(0.31, 0.17)).r - 0.5;
	vec3 c = cor_da(0, p, n);
	float m[7];
	m[0] = 1.0;
	m[1] = COLOR.r;
	m[2] = COLOR.g;
	m[3] = COLOR.b;
	m[4] = COLOR.a;
	m[5] = m56.x;
	m[6] = m56.y;
	for (int k = 1; k < 7; k++) {
		if (k >= n_camadas) {
			break;
		}
		// borda com quebra (não fica um degradê liso de pincel)
		float w = smoothstep(0.3, 0.7, m[k] + quebra * 0.4);
		c = mix(c, cor_da(k, p, n), w);
	}
	if (grade_ligada > 0.5) {
		vec2 q = (p - grade_origem) / grade_lado;
		vec2 l = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-5));
		float linha = 1.0 - clamp(min(l.x, l.y), 0.0, 1.0);
		float some = 1.0 - smoothstep(grade_raio * 0.55, grade_raio, distance(p, grade_centro));
		c = mix(c, grade_cor.rgb * 0.8, grade_cor.a * 0.8 * linha * some);
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
