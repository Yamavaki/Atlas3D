// Grade do jogo desenhada no próprio chão (terreno, piso, degrau, telhado andável): segue o relevo e os
// andares sem malha extra. Quem liga e põe lado, origem, cor e centro é a GradeVisivel do editor.
// Jeitos: grade_ligada = 1 em todo lugar; grade_local = 1 só perto do mouse (grade_mouse, grade_local_raio).
// Marcas (MarcasGrade): casas pintadas com cor (mouse, destino, área de magia), cada uma numa altura.
uniform float grade_ligada = 0.0;
uniform float grade_local = 0.0;
uniform vec3 grade_mouse = vec3(0.0, -1.0e6, 0.0);
uniform float grade_local_raio = 3.0;
uniform float grade_lado = 1.5;
uniform vec2 grade_origem = vec2(0.0);
uniform vec4 grade_cor : source_color = vec4(1.0, 1.0, 1.0, 0.28);
uniform vec2 grade_centro = vec2(0.0);
uniform float grade_raio = 60.0;
uniform sampler2D grade_marcas : filter_nearest, repeat_disable, hint_default_transparent;
uniform sampler2D grade_marcas_y : filter_nearest, repeat_disable;
uniform vec4 grade_janela = vec4(0.0, 0.0, 0.0, 0.0);  // casa do canto (x, z) e tamanho (casas); 0 = sem marcas
const float GRADE_FAIXA = 0.8;  // MarcasGrade.FAIXA

// Quanto da linha da grade cobre o ponto p (mundo): 0 fora da linha, até grade_cor.a em cima dela.
float grade_linha_3d(vec3 p) {
	float liga = max(grade_ligada, grade_local);
	if (liga < 0.5) {
		return 0.0;
	}
	vec2 q = (p.xz - grade_origem) / grade_lado;
	vec2 l = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-5));
	float linha = 1.0 - clamp(min(l.x, l.y), 0.0, 1.0);
	float some = 1.0 - smoothstep(grade_raio * 0.55, grade_raio, distance(p.xz, grade_centro));
	// de muito longe a casa fica menor que uns pixels: a grade some em vez de virar chiado
	some *= 1.0 - smoothstep(0.12, 0.3, max(fwidth(q).x, fwidth(q).y));
	if (grade_ligada < 0.5) {
		// só perto do mouse (e do chão dele): some aos poucos até grade_local_raio casas
		float d = distance(p.xz, grade_mouse.xz) / grade_lado;
		some *= 1.0 - smoothstep(grade_local_raio * 0.5, grade_local_raio, d);
		some *= 1.0 - smoothstep(GRADE_FAIXA, GRADE_FAIXA * 2.0, abs(p.y - grade_mouse.y));
	}
	return grade_cor.a * linha * some;
}

// Compatível com quem só tem x e z (sem altura): conta como se estivesse na altura do mouse.
float grade_linha(vec2 p) {
	return grade_linha_3d(vec3(p.x, grade_mouse.y, p.y));
}

// Cor e força da marca da casa em p (mundo): alpha 0 sem marca. Borda da casa um pouco mais forte.
vec4 grade_marca(vec3 p) {
	if (grade_janela.z < 0.5) {
		return vec4(0.0);
	}
	vec2 q = (p.xz - grade_origem) / grade_lado;
	vec2 casa = floor(q) - grade_janela.xy;
	if (casa.x < 0.0 || casa.y < 0.0 || casa.x >= grade_janela.z || casa.y >= grade_janela.w) {
		return vec4(0.0);
	}
	vec2 uv = (casa + 0.5) / grade_janela.zw;
	vec4 c = texture(grade_marcas, uv);
	float y = texture(grade_marcas_y, uv).r;
	if (y > -1.0e5 && abs(p.y - y) > GRADE_FAIXA) {
		return vec4(0.0);
	}
	vec2 f = abs(fract(q) - 0.5);
	float borda = smoothstep(0.38, 0.48, max(f.x, f.y));
	return vec4(c.rgb, c.a * mix(0.35, 1.0, borda));
}

// Grade e marcas juntas sobre a cor do chão c no ponto p (mundo).
vec3 grade_aplicar(vec3 c, vec3 p) {
	c = mix(c, grade_cor.rgb * 0.8, 0.8 * grade_linha_3d(p));
	vec4 m = grade_marca(p);
	return mix(c, m.rgb, m.a);
}
