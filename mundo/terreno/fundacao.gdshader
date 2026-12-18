// Fundação de pedra (Fundacao): blocos de pedra em fiadas desencontradas, feitos na conta (sem textura de
// arquivo). UV em metros: x ao longo da borda da casa, y para baixo a partir do piso.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 cor : source_color = vec4(0.47, 0.45, 0.41, 1.0);
uniform vec4 cor2 : source_color = vec4(0.36, 0.34, 0.31, 1.0);
uniform vec4 argamassa : source_color = vec4(0.24, 0.23, 0.21, 1.0);
uniform vec2 bloco = vec2(0.62, 0.3);  // m: comprimento e altura da pedra
uniform float junta = 0.025;  // m: largura da argamassa

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float ruido(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 m = UV;
	float fiada = floor(m.y / bloco.y);
	float desloca = hash(vec2(fiada, 7.0)) * bloco.x;  // cada fiada começa num ponto
	vec2 q = vec2(m.x + desloca, m.y);
	vec2 id = vec2(floor(q.x / bloco.x), fiada);
	vec2 dentro = vec2(mod(q.x, bloco.x), mod(q.y, bloco.y));
	float borda = min(min(dentro.x, bloco.x - dentro.x), min(dentro.y, bloco.y - dentro.y));
	float largura = fwidth(m.x) + fwidth(m.y);
	float pedra = smoothstep(junta, junta + largura + 0.01, borda);
	float h = hash(id);
	float n = ruido(m * 9.0) * 0.6 + ruido(m * 31.0) * 0.4;
	vec3 c = mix(cor.rgb, cor2.rgb, h) * (0.86 + 0.28 * n);
	// beirada da pedra um pouco mais escura (volume) e argamassa funda
	c *= mix(0.78, 1.0, smoothstep(0.0, 0.06, borda));
	ALBEDO = mix(argamassa.rgb, c, pedra);
	ROUGHNESS = 0.95;
	SPECULAR = 0.3;
	AO = mix(0.55, 1.0, pedra);
	AO_LIGHT_AFFECT = 0.6;
}
