// Névoa de guerra e luz pintada, num quadro que cobre a tela (um desenho só).
// Lê a cor e a profundidade da cena, acha o ponto do mundo de cada pixel e consulta as texturas
// da Nevoa (visível, explorado, luz) pela posição X-Z. Funciona no Compatibility e no Mobile.
shader_type spatial;
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, blend_mix;

uniform sampler2D tela : hint_screen_texture, filter_linear;
uniform sampler2D profundidade : hint_depth_texture, filter_nearest;
uniform sampler2D tex_visivel : filter_linear;
uniform sampler2D tex_explorado : filter_linear;
uniform sampler2D tex_luz : filter_linear;
uniform sampler2D tex_coberto : filter_linear;
// névoa entre andares: camada 0 = andar do token; 1 a 3 = outros andares vistos pelos vãos. Cada pixel usa a
// camada cuja faixa de altura (y do mundo) o contém; fora de todas, fica escuro.
uniform sampler2D tex_visivel1 : filter_linear;
uniform sampler2D tex_explorado1 : filter_linear;
uniform sampler2D tex_visivel2 : filter_linear;
uniform sampler2D tex_explorado2 : filter_linear;
uniform sampler2D tex_visivel3 : filter_linear;
uniform sampler2D tex_explorado3 : filter_linear;
uniform int camadas = 1;
uniform vec2 faixa0 = vec2(-1.0e5, 1.0e5);
uniform vec2 faixa1 = vec2(0.0);
uniform vec2 faixa2 = vec2(0.0);
uniform vec2 faixa3 = vec2(0.0);
uniform vec2 origem = vec2(0.0);
uniform vec2 tamanho = vec2(1.0);
uniform bool com_nevoa = false;
uniform bool com_luz = false;
uniform bool com_coberto = false;
uniform float sombra_coberto = 0.42;  // nível baixo: debaixo de laje ou telhado o sol (sem sombra) não entra
uniform float explorado_brilho = 0.4;
uniform vec3 explorado_cor : source_color = vec3(0.62, 0.66, 0.8);
uniform float ganho_luz = 0.75;
uniform vec2 luz_y = vec2(-1.0e5, 1.0e5);  // a luz pintada vale só entre estas alturas (o andar que se vê)

void vertex() {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
#else
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
#endif
}

void fragment() {
	vec3 cor = texture(tela, SCREEN_UV).rgb;
	float d = texture(profundidade, SCREEN_UV).x;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(SCREEN_UV, d) * 2.0 - 1.0;
	bool fundo = d >= 0.99999;
#else
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, d);
	bool fundo = d <= 0.00001;
#endif
	vec4 w = INV_VIEW_MATRIX * INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	vec3 mundo = w.xyz / w.w;
	vec2 uv = (mundo.xz - origem) / tamanho;
	float dentro = (fundo || uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) ? 0.0 : 1.0;
	float no_andar = step(luz_y.x, mundo.y) * step(mundo.y, luz_y.y);
	vec3 fator = vec3(1.0);
	if (com_coberto) {
		float cb = texture(tex_coberto, uv).r * dentro * no_andar;
		fator = vec3(mix(1.0, sombra_coberto, cb));
	}
	if (com_luz) {
		vec3 l = texture(tex_luz, uv).rgb * dentro * no_andar;
		// sobe suave: várias tochas juntas não estouram
		l = l / (1.0 + l * 0.6);
		fator += l * ganho_luz;
	}
	cor *= fator;
	if (com_nevoa) {
		float y = mundo.y;
		float v = 0.0;
		float e = 0.0;
		if (y >= faixa0.x && y < faixa0.y) {
			v = texture(tex_visivel, uv).r;
			e = texture(tex_explorado, uv).r;
		} else if (camadas > 1 && y >= faixa1.x && y < faixa1.y) {
			v = texture(tex_visivel1, uv).r;
			e = texture(tex_explorado1, uv).r;
		} else if (camadas > 2 && y >= faixa2.x && y < faixa2.y) {
			v = texture(tex_visivel2, uv).r;
			e = texture(tex_explorado2, uv).r;
		} else if (camadas > 3 && y >= faixa3.x && y < faixa3.y) {
			v = texture(tex_visivel3, uv).r;
			e = texture(tex_explorado3, uv).r;
		}
		v *= dentro;
		e *= dentro;
		vec3 cinza = vec3(dot(cor, vec3(0.3, 0.59, 0.11))) * explorado_cor * explorado_brilho;
		cor = mix(cinza * e, cor, v);
	}
	ALBEDO = cor;
}
