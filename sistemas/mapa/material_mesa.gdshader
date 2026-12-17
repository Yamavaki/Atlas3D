// Material das paredes, pisos e escadas da Mesa 3D: o mesmo que o StandardMaterial3D fazia
// (cor e normal em triplanar no mundo, aspereza), mais o "recorte do foco": o que está entre a câmera
// e o token que se vê, perto dele na tela, se desfaz em pontinhos (como no Baldur's Gate 3).
// A sombra não muda (no passe de sombra nada é recortado). Funciona no Compatibility.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 tinta : source_color = vec4(1.0);
uniform sampler2D textura_cor : source_color, filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D textura_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool com_normal = false;
uniform float forca_normal = 1.0;
uniform float aspereza : hint_range(0.0, 1.0) = 0.9;
uniform vec3 escala = vec3(0.5);  // repetições por metro

// foco: xyz = ponto do token no mundo (altura do peito), w = 1 liga o recorte
uniform vec4 foco = vec4(0.0);
uniform float foco_raio = 0.32;   // raio na tela (1 = meia altura da tela)
uniform float foco_folga = 0.8;   // só recorta o que está pelo menos isto (m) mais perto da câmera que o token
uniform float foco_pe = 0.85;     // não recorta abaixo dos pés do token (o chão em volta dele fica)

varying vec3 peso;
varying vec3 pos_tri;

void vertex() {
	peso = abs(normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz));
	peso /= dot(peso, vec3(1.0));
	pos_tri = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * escala * vec3(1.0, -1.0, 1.0);
}

vec4 triplanar(sampler2D s, vec3 w, vec3 p) {
	return texture(s, p.xy) * w.z + texture(s, p.xz) * w.y + texture(s, p.zy * vec2(-1.0, 1.0)) * w.x;
}

float ruido(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	if (foco.w > 0.5 && !IN_SHADOW_PASS) {
		vec3 pw = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float d_frag = distance(CAMERA_POSITION_WORLD, pw);
		float d_foco = distance(CAMERA_POSITION_WORLD, foco.xyz);
		if (d_frag < d_foco - foco_folga && pw.y > foco.y - foco_pe) {
			vec4 cf = PROJECTION_MATRIX * VIEW_MATRIX * vec4(foco.xyz, 1.0);
			vec4 cp = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
			vec2 a = cf.xy / cf.w;
			vec2 b = cp.xy / cp.w;
			float aspecto = VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
			float dist = length((b - a) * vec2(aspecto, 1.0));
			float dentro = 1.0 - smoothstep(foco_raio * 0.65, foco_raio, dist);
			if (ruido(floor(FRAGCOORD.xy)) < dentro * 0.93) {
				discard;
			}
		}
	}
	ALBEDO = tinta.rgb * triplanar(textura_cor, peso, pos_tri).rgb;
	ROUGHNESS = aspereza;
	SPECULAR = 0.5;
	if (com_normal) {
		NORMAL_MAP = triplanar(textura_normal, peso, pos_tri).rgb;
		NORMAL_MAP_DEPTH = forca_normal;
	}
}
