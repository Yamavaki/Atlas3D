class_name RaioTela
extends RefCounted
## Raio do mouse: de um ponto da tela para o mundo (ou para o espaço de uma construção).
## Entrada: câmera, ponto da tela e, se quiser, a transformação do espaço local. Saída: pontos ou null.
## Um lugar só para a conta "onde o mouse corta esta altura", que todas as ferramentas usam.


## Ponto (3D, no espaço de xf) onde o raio do mouse corta o plano horizontal de altura y desse espaço.
## null se o raio corre paralelo ao plano ou o plano fica atrás da câmera.
static func no_plano(cam: Camera3D, tela: Vector2, y: float, xf := Transform3D.IDENTITY) -> Variant:
	if cam == null:
		return null
	var inv := xf.affine_inverse()
	var o := inv * cam.project_ray_origin(tela)
	var d := inv.basis * cam.project_ray_normal(tela)
	if absf(d.y) < 1e-6:
		return null
	var t := (y - o.y) / d.y
	if t <= 0.0:
		return null
	return o + d * t


## O mesmo, só x e z (planta). null se não corta.
static func no_plano_2d(cam: Camera3D, tela: Vector2, y: float, xf := Transform3D.IDENTITY) -> Variant:
	var p = no_plano(cam, tela, y, xf)
	if p == null:
		return null
	return Vector2(p.x, p.z)
