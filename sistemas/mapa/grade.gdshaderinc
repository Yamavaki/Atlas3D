// Grade do jogo desenhada no próprio chão (terreno, piso, degrau, telhado andável): segue o relevo e os
// andares sem malha extra. Quem liga e põe lado, origem, cor e centro é a GradeVisivel do editor.
uniform float grade_ligada = 0.0;
uniform float grade_lado = 1.5;
uniform vec2 grade_origem = vec2(0.0);
uniform vec4 grade_cor : source_color = vec4(1.0, 1.0, 1.0, 0.28);
uniform vec2 grade_centro = vec2(0.0);
uniform float grade_raio = 60.0;

// Quanto da linha da grade cobre o ponto p (x, z do mundo): 0 fora da linha, 1 em cima dela.
float grade_linha(vec2 p) {
	if (grade_ligada < 0.5) {
		return 0.0;
	}
	vec2 q = (p - grade_origem) / grade_lado;
	vec2 l = abs(fract(q - 0.5) - 0.5) / max(fwidth(q), vec2(1e-5));
	float linha = 1.0 - clamp(min(l.x, l.y), 0.0, 1.0);
	float some = 1.0 - smoothstep(grade_raio * 0.55, grade_raio, distance(p, grade_centro));
	// de muito longe a casa fica menor que uns pixels: a grade some em vez de virar chiado
	some *= 1.0 - smoothstep(0.12, 0.3, max(fwidth(q).x, fwidth(q).y));
	return grade_cor.a * linha * some;
}
