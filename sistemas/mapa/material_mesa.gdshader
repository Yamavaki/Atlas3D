// Material das paredes, pisos e escadas da Mesa 3D: o mesmo que o StandardMaterial3D fazia
// (cor e normal em triplanar no mundo, aspereza), mais o recorte das paredes como no The Sims: a parede
// inteira que a câmera olha de frente, com cômodo atrás, fica um toco (RecorteParedes decide, por índice
// de parede no UV2.x, e manda a altura do corte numa textura). O avesso faz a tampa do toco (deitada, mais escura) e uma linha fina marca a beirada.
// A sombra não muda (no passe de sombra nada é cortado). Funciona no Compatibility.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 tinta : source_color = vec4(1.0);
uniform sampler2D textura_cor : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D textura_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool com_normal = false;
uniform float forca_normal = 1.0;
uniform float aspereza : hint_range(0.0, 1.0) = 0.9;
uniform vec3 escala = vec3(0.5);  // repetições por metro
uniform bool por_uv = false;      // textura pela UV da malha (em metros), não pelo mundo: telhados
// editor de materiais (Etapa 8): giro, deslocamento (fração da repetição), repetição extra em X e Y e
// ajustes de cor. Com os padrões o resultado é o de antes (com_ajustes = false pula as contas de cor).
uniform float giro = 0.0;  // radianos
uniform vec2 deslocamento = vec2(0.0);
uniform vec2 repeticao = vec2(1.0);
uniform bool com_ajustes = false;
uniform float brilho = 0.0;      // -1..1
uniform float contraste = 1.0;   // 0..2
uniform float saturacao = 1.0;   // 0..2
uniform float matiz = 0.0;       // radianos
uniform bool com_cor2 = false;
uniform vec4 cor2 : source_color = vec4(1.0);  // tinge as partes claras da textura (a tinta fica nas escuras)

// recorte das paredes (RecorteParedes): por índice de parede (UV2.x), a altura do corte no mundo
uniform sampler2D cortes : filter_nearest, repeat_disable;
uniform bool com_cortes = false;
// corte de andar nos lotes (LotesDesenho): por camada (UV2.y), 1 aparece, 0 cortada (fica só a sombra)
uniform sampler2D camadas : filter_nearest, repeat_disable;
uniform bool com_camadas = false;
varying float escondido;

varying vec3 peso;
varying vec3 pos_tri;
varying float corte_y;
varying float escada;
uniform float brilho_escada = 0.3;  // a escada aparece mesmo no escuro embaixo da laje
varying float parede;  // índice da parede (UV2.x): > 0 é parede (o topo dela não leva grade)
varying vec3 mundo;
// pintura das formas modeladas (Etapa 8B, B6): máscara 3D no espaço da forma (um canal por camada) e até
// 4 camadas com cor e textura (fatias de um Texture2DArray, como as camadas do terreno). Só nas formas.
uniform bool com_pintura = false;
uniform sampler3D pintura : filter_linear, repeat_disable, hint_default_black;
uniform vec3 pint_origem = vec3(0.0);
uniform vec3 pint_tam = vec3(1.0);
uniform vec3 pint_cores[4];
uniform sampler2DArray texturas : source_color, filter_linear_mipmap, repeat_enable;
uniform int tex_indice[4];
uniform float tex_escala[4];
uniform float tex_giro[4];
uniform float tex_luz[4];
varying vec3 local;
#include "res://sistemas/mapa/grade.gdshaderinc"
const float GRADE_DEITADO = 0.64;  // normal.y mínima de chão que leva grade (até ~50°, como o telhado andável)

void vertex() {
	peso = abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
	peso /= dot(peso, vec3(1.0));
	pos_tri = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * escala * vec3(1.0, -1.0, 1.0);
	corte_y = 1.0e6;
	escada = UV2.x < -0.5 ? 1.0 : 0.0;
	parede = UV2.x;
	mundo = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local = VERTEX;
	escondido = 0.0;
	int k = int(UV2.y + 0.5);
	if (com_camadas && k > 0) {
		escondido = texelFetch(camadas, ivec2(k % 256, k / 256), 0).r < 0.5 ? 1.0 : 0.0;
	}
	int i = int(UV2.x + 0.5);
	if (com_cortes && i > 0) {
		corte_y = texelFetch(cortes, ivec2(i % 256, i / 256), 0).r;
	}
}

// giro, repetição e deslocamento numa coordenada da textura (em repetições)
vec2 arrumar(vec2 uv) {
	uv *= repeticao;
	float c = cos(giro);
	float s = sin(giro);
	return vec2(c * uv.x - s * uv.y, s * uv.x + c * uv.y) + deslocamento;
}

vec4 triplanar(sampler2D s, vec3 w, vec3 p) {
	return texture(s, arrumar(p.xy)) * w.z + texture(s, arrumar(p.xz)) * w.y + texture(s, arrumar(p.zy * vec2(-1.0, 1.0))) * w.x;
}

// a cor da textura com a tinta (e a segunda cor) e os ajustes de brilho, contraste, saturação e matiz
vec3 colorir(vec3 t) {
	vec3 tinta_ = tinta.rgb;
	if (com_cor2) {
		float l = dot(t, vec3(0.299, 0.587, 0.114));
		tinta_ = mix(tinta.rgb, cor2.rgb, smoothstep(0.05, 0.6, l));
	}
	vec3 c = t * tinta_;
	if (com_ajustes) {
		// matiz: giro em volta do eixo cinza (YIQ)
		if (abs(matiz) > 0.001) {
			mat3 a_yiq = mat3(vec3(0.299, 0.596, 0.211), vec3(0.587, -0.274, -0.523), vec3(0.114, -0.322, 0.312));
			mat3 de_yiq = mat3(vec3(1.0, 1.0, 1.0), vec3(0.956, -0.272, -1.106), vec3(0.621, -0.647, 1.703));
			vec3 yiq = a_yiq * c;
			float h = matiz;
			yiq.yz = vec2(cos(h) * yiq.y - sin(h) * yiq.z, sin(h) * yiq.y + cos(h) * yiq.z);
			c = de_yiq * yiq;
		}
		float l2 = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(vec3(l2), c, saturacao);
		c = (c - 0.18) * contraste + 0.18;  // 0,18 = cinza médio em linear
		c += brilho * 0.5;
		c = max(c, vec3(0.0));
	}
	return c;
}

// cor da camada k da pintura: a cor tinge a textura (com a luz média dela tirada), triplanar no mundo
vec3 cor_pintura(int k) {
	vec3 c = pint_cores[k];
	if (tex_indice[k] >= 0) {
		float g = tex_giro[k];
		mat2 r = mat2(vec2(cos(g), sin(g)), vec2(-sin(g), cos(g)));
		vec3 p = mundo * tex_escala[k];
		float f = float(tex_indice[k]);
		vec3 t = texture(texturas, vec3(r * p.xz, f)).rgb * peso.y + texture(texturas, vec3(r * p.xy, f)).rgb * peso.z
			+ texture(texturas, vec3(r * p.zy, f)).rgb * peso.x;
		c *= mix(vec3(1.0), t / tex_luz[k], 0.8);
	}
	return c;
}

void fragment() {
	bool aresta = false;  // beirada do corte: uma linha escura marca o topo do toco
	// as câmeras do olho do token (OlhoVisao, camada 13) veem a parede inteira: o recorte é só da tela
	bool olho_token = (CAMERA_VISIBLE_LAYERS & 4096u) != 0u;
	if (!IN_SHADOW_PASS && escondido > 0.5) {
		discard;  // andar cortado: só a sombra
	}
	if (!IN_SHADOW_PASS && !olho_token && corte_y < 1.0e5) {
		float y = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
		if (y > corte_y) {
			discard;
		}
		aresta = y > corte_y - 0.02;
	}
	if (!FRONT_FACING && parede > 0.5) {
		// parede cortada vista por cima: o avesso faz de "tampa" do toco, deitada e um pouco mais
		// escura que a parede (como no The Sims), em vez de um buraco preto
		// o avesso fica dentro da sombra da própria parede (no passe de sombra nada é cortado):
		// um pouco de brilho próprio para a tampa não sumir no escuro
		vec3 tampa = colorir(triplanar(textura_cor, vec3(0.0, 1.0, 0.0), pos_tri).rgb);
		ALBEDO = tampa * 0.5;
		EMISSION = tampa * 0.22;
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else if (!FRONT_FACING || aresta) {
		// avesso de outras peças, ou a beirada fina do corte: escuro e fosco
		ALBEDO = tinta.rgb * (aresta ? 0.3 : 0.06);
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		if (por_uv) {
			vec2 uv = arrumar(UV * escala.xy);
			ALBEDO = colorir(texture(textura_cor, uv).rgb);
			if (com_normal) {
				NORMAL_MAP = texture(textura_normal, uv).rgb;
				NORMAL_MAP_DEPTH = forca_normal;
			}
		} else {
			ALBEDO = colorir(triplanar(textura_cor, peso, pos_tri).rgb);
			if (com_normal) {
				NORMAL_MAP = triplanar(textura_normal, peso, pos_tri).rgb;
				NORMAL_MAP_DEPTH = forca_normal;
			}
		}
		if (com_pintura) {
			vec4 w = texture(pintura, (local - pint_origem) / pint_tam);
			for (int k = 0; k < 4; k++) {
				if (w[k] > 0.004) {
					ALBEDO = mix(ALBEDO, cor_pintura(k), smoothstep(0.0, 1.0, w[k]));
				}
			}
		}
		vec3 n_mundo = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		if (parede < 0.5 && n_mundo.y > GRADE_DEITADO) {
			ALBEDO = grade_aplicar(ALBEDO, mundo);
		}
		ROUGHNESS = aspereza;
		SPECULAR = 0.5;
		EMISSION = ALBEDO * brilho_escada * escada;
	}
}
