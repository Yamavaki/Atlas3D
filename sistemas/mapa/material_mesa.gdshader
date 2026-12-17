// Material das paredes, pisos e escadas da Mesa 3D: o mesmo que o StandardMaterial3D fazia
// (cor e normal em triplanar no mundo, aspereza), mais o "recorte do foco": a parede que fica entre a
// câmera e o foco (o token que se vê, ou o centro da câmera para o mestre) é cortada baixa, como um
// toco, numa área grande em volta do foco na tela. A borda da área sobe em curva (sem chuvisco), e o
// miolo e a beirada da parede cortada aparecem escuros, para se ver onde ela está. A sombra não muda (no passe de
// sombra nada é cortado). Escadas não são cortadas (COLOR.r = 0 na malha). Funciona no Compatibility.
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

// foco: xyz = pés do token (ou o ponto do chão no centro da câmera), w = 1 liga o recorte
uniform vec4 foco = vec4(0.0);
uniform float foco_raio = 0.45;   // raio na tela onde a parede fica baixa (1 = meia altura da tela)
uniform float foco_borda = 0.35;  // largura da borda, onde o corte sobe até a parede inteira
uniform float foco_folga = 0.6;   // só corta o que está pelo menos isto (m) mais perto da câmera que o foco
uniform float foco_toco = 0.6;    // altura (m) que a parede da frente fica, acima dos pés

varying vec3 peso;
varying vec3 pos_tri;
varying float cortavel;

void vertex() {
	peso = abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
	peso /= dot(peso, vec3(1.0));
	pos_tri = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * escala * vec3(1.0, -1.0, 1.0);
	cortavel = COLOR.r;
}

vec4 triplanar(sampler2D s, vec3 w, vec3 p) {
	return texture(s, p.xy) * w.z + texture(s, p.xz) * w.y + texture(s, p.zy * vec2(-1.0, 1.0)) * w.x;
}

void fragment() {
	bool aresta = false;  // beirada do corte: uma linha escura mostra onde a parede foi cortada
	if (foco.w > 0.5 && !IN_SHADOW_PASS && cortavel > 0.5) {
		vec3 pw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float d_frag = distance(CAMERA_POSITION_WORLD, pw);
		float d_foco = distance(CAMERA_POSITION_WORLD, foco.xyz);
		if (d_frag < d_foco - foco_folga) {
			vec4 cf = PROJECTION_MATRIX * VIEW_MATRIX * vec4(foco.xyz, 1.0);
			vec4 cp = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
			float aspecto = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
			float dist = length((cp.xy / cp.w - cf.xy / cf.w) * vec2(aspecto, 1.0));
			float sobe = smoothstep(foco_raio, foco_raio + foco_borda, dist);
			float corte = foco.y + foco_toco + sobe * 6.0;
			if (pw.y > corte) {
				discard;
			}
			aresta = sobe < 0.999 && pw.y > corte - 0.07;
		}
	}
	if (!FRONT_FACING || aresta) {
		// o avesso (dentro da parede cortada): escuro e fosco, marca onde a parede está
		ALBEDO = tinta.rgb * 0.06;
		ROUGHNESS = 1.0;
		SPECULAR = 0.0;
	} else {
		if (por_uv) {
			vec2 uv = UV * escala.xy;
			ALBEDO = tinta.rgb * texture(textura_cor, uv).rgb;
			if (com_normal) {
				NORMAL_MAP = texture(textura_normal, uv).rgb;
				NORMAL_MAP_DEPTH = forca_normal;
			}
		} else {
			ALBEDO = tinta.rgb * triplanar(textura_cor, peso, pos_tri).rgb;
			if (com_normal) {
				NORMAL_MAP = triplanar(textura_normal, peso, pos_tri).rgb;
				NORMAL_MAP_DEPTH = forca_normal;
			}
		}
		ROUGHNESS = aspereza;
		SPECULAR = 0.5;
	}
}
