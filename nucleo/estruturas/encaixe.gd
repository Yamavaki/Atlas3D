class_name Encaixe
extends RefCounted
## Para onde vai o ponto do mouse ao desenhar paredes: nó que já existe, parede, grade ou ângulo.
## Entrada: ponto (no espaço da construção), o andar, a grade e as opções. Saída: {p, tipo, id}.
## Não desenha nada e não muda a receita.
##
## Ordem: nó perto > parede perto (quando a grade não cai em cima dela) > grade > livre.
## Com "angulo" (Shift), a direção a partir de "de" anda de 15 em 15° e o comprimento de casa em casa.

const PASSO_ANGULO := 15.0


## opc: raio (m), na_grade (bool), subdiv (1 = casa, 2 = meia casa...), de (Vector2 ou null),
##      angulo (bool), ignorar_no (id que não conta, por exemplo o nó sendo arrastado).
static func calcular(p: Vector2, andar: Dictionary, grade: Grade, opc := {}) -> Dictionary:
	var raio := float(opc.get("raio", 0.3))
	var na_grade := bool(opc.get("na_grade", true))
	var subdiv := int(opc.get("subdiv", 1))
	var de = opc.get("de", null)
	var ignorar := String(opc.get("ignorar_no", ""))
	var A := andar
	if ignorar != "":
		A = _sem_no(andar, ignorar)
	if bool(opc.get("angulo", false)) and de != null:
		var v: Vector2 = p - de
		if v.length() > 1e-4:
			var ang := snappedf(rad_to_deg(v.angle()), PASSO_ANGULO)
			var comp := v.length()
			if na_grade:
				var passo := grade.lado_m / maxi(subdiv, 1)
				comp = maxf(passo, snappedf(comp, passo))
			return {"p": de + Vector2.from_angle(deg_to_rad(ang)) * comp, "tipo": "angulo", "id": ""}
	var no := EdicaoParedes.no_perto(A, p, raio)
	if not no.is_empty():
		return {"p": no.p, "tipo": "no", "id": no.id}
	var perto_t := EdicaoParedes.trecho_perto(A, p, raio * 0.5)
	if na_grade:
		var g := grade.encaixar(p, subdiv)
		if not perto_t.is_empty():
			var na_linha := EdicaoParedes.trecho_perto(A, g, EdicaoParedes.TOL)
			if na_linha.is_empty() or na_linha.id != perto_t.id:
				return {"p": perto_t.p, "tipo": "trecho", "id": perto_t.id}
			return {"p": g, "tipo": "trecho", "id": perto_t.id}
		return {"p": g, "tipo": "grade", "id": ""}
	if not perto_t.is_empty():
		return {"p": perto_t.p, "tipo": "trecho", "id": perto_t.id}
	return {"p": p, "tipo": "livre", "id": ""}


static func _sem_no(andar: Dictionary, id: String) -> Dictionary:
	var A := andar.duplicate()
	A["nos"] = andar.get("nos", []).filter(func(n): return String(n.get("id", "")) != id)
	A["trechos"] = andar.get("trechos", []).filter(func(t): return String(t.get("de", "")) != id and String(t.get("para", "")) != id)
	return A
