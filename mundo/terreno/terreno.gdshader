// Terreno pintado em camadas (como no Photoshop): a primeira cobre tudo; cada uma de cima cobre as de
// baixo onde a máscara dela está pintada (texturas mascaras_a r,g,b,a e mascaras_b r,g, um pixel por
// ponto do terreno: MascarasTerreno). Cada camada tem duas cores misturadas por ruído e, se quiser, uma
// textura (fatia do Texture2DArray, TexturasTerreno) com tamanho em metros e giro; a cor tinge a textura
// (a textura entra dividida pela luz média dela). Só lê a textura da camada que aparece no pixel.
shader_type spatial;
render_mode cull_back;

uniform int n_camadas = 1;
uniform vec3 cores[7];
uniform vec3 cores2[7];
uniform sampler2DArray texturas : source_color, filter_linear_mipmap, repeat_enable;
uniform int tex_indice[7];  // fatia da camada; -1 = sem textura
uniform float tex_escala[7];  // 1 / metros
uniform float tex_giro[7];  // radianos
uniform float tex_luz[7];  // luz média da textura (linear)
uniform sampler2D ruido : hint_default_white, repeat_enable, filter_linear_mipmap;
uniform sampler2D mascaras_a : hint_default_black, repeat_disable, filter_linear;
uniform sampler2D mascaras_b : hint_default_black, repeat_disable, filter_linear;
uniform vec2 masc_origem = vec2(0.0);  // ponto (i, j) do pixel 0
uniform vec2 masc_tam = vec2(1.0);  // pixels
uniform float masc_lado = 1.0;  // metros entre pontos
// cavernas (MascaraCavernas): onde a imagem é branca o terreno some (boca rasa, ou caverna aberta)
uniform bool com_caverna = false;
uniform sampler2D mascara_caverna : filter_linear, repeat_disable, hint_default_black;
uniform vec2 cav_origem = vec2(0.0);
uniform vec2 cav_tam = vec2(1.0);  // metros
#include "res://sistemas/mapa/grade.gdshaderinc"

varying vec3 mundo;

void vertex() {
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 cor_da(int k, vec2 p, float n) {
	vec3 c = mix(cores[k], cores2[k], smoothstep(0.35, 0.68, n));
	if (tex_indice[k] >= 0) {
		float s = sin(tex_giro[k]);
		float co = cos(tex_giro[k]);
		vec2 uv = mat2(vec2(co, s), vec2(-s, co)) * p * tex_escala[k];
		// 0,8: a textura dá o desenho sem estourar o contraste da cor escolhida
		c *= mix(vec3(1.0), texture(texturas, vec3(uv, float(tex_indice[k]))).rgb / tex_luz[k], 0.8);
	}
	return c;
}

void fragment() {
	vec2 p = mundo.xz;
	if (com_caverna) {
		vec2 uvc = (p - cav_origem + vec2(0.25)) / cav_tam;
		if (uvc.x >= 0.0 && uvc.y >= 0.0 && uvc.x <= 1.0 && uvc.y <= 1.0 && texture(mascara_caverna, uvc).r > 0.5) {
			discard;
		}
	}
	float n = texture(ruido, p * 0.09).r * 0.6 + texture(ruido, p * 0.37).r * 0.4;
	float quebra = texture(ruido, p * 0.71 + vec2(0.31, 0.17)).r - 0.5;
	vec3 c = cor_da(0, p, n);
	vec2 uv = (p / masc_lado - masc_origem + 0.5) / masc_tam;
	vec4 ma = texture(mascaras_a, uv);
	vec2 mb = texture(mascaras_b, uv).rg;
	float m[7];
	m[0] = 1.0;
	m[1] = ma.r;
	m[2] = ma.g;
	m[3] = ma.b;
	m[4] = ma.a;
	m[5] = mb.x;
	m[6] = mb.y;
	for (int k = 1; k < 7; k++) {
		if (k >= n_camadas) {
			break;
		}
		// borda com quebra (não fica um degradê liso de pincel)
		float w = smoothstep(0.3, 0.7, m[k] + quebra * 0.4);
		if (w > 0.001) {
			c = mix(c, cor_da(k, p, n), w);
		}
	}
	c = grade_aplicar(c, mundo);
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
