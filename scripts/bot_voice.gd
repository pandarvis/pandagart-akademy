extends RefCounted
## Point d’entrée unique pour le texte. Le conseil fixe le sujet et le tirage.

const LINES := {
	"declaration": ["Nous vous déclarons la guerre. Il reste douze heures avant le premier combat.",
		"Nous entrons en guerre contre vous. Le préavis est de douze heures."],
	"peace": ["Nous proposons de quitter cette guerre. Acceptez-vous la paix ?",
		"Épargnons nos gens. Nous sommes prêts à quitter cette guerre."],
	"accepted": ["Nous acceptons votre paix. Que les armes se taisent.",
		"Votre offre est acceptée. Vous pouvez retirer vos troupes."],
	"request": ["Notre trésor s’épuise. Pourriez-vous nous envoyer des écus ?",
		"Votre aide en écus ferait une différence à la cité. Pouvons-nous compter sur vous ?"],
	"thanks": ["Merci pour vos %d écus. Nous nous souviendrons de votre aide.",
		"Vos %d écus sont bien arrivés. Notre cité vous en remercie."],
	"gift": ["Nous vous envoyons %d écus. Puissent-ils vous aider.",
		"Notre cité partage ses réserves avec vous. Vous recevez %d écus."],
	"threat": ["Nos troupes se mettent en marche vers vos terres.",
		"Nous avons envoyé nos soldats à votre frontière."],
	"betrayal": ["Notre ancien accord prend fin. Nous entrons en guerre contre vous. Préavis de douze heures.",
		"Nous changeons de camp. Vous avez douze heures avant les combats."],
}
const SALUTES := {
	"aube": ["Que la lumière veille sur vos gens.", "Au nom du Cercle de l’Aube."],
	"cendres": ["Puissent vos foyers tenir.", "Le Pacte des Cendres vous salue."],
	"humains": ["Notre conseil vous écrit.", "Message de notre état-major."],
}


static func message(context: Dictionary) -> String:
	var choices: Array = LINES.get(context.get("kind"), [])
	if choices.is_empty():
		return ""
	var variant := int(context.get("variant", 0))
	var body: String = choices[posmod(variant, choices.size())]
	if context.get("kind") in ["thanks", "gift"]:
		body = body % int(context["amount"])
	if float(context.get("anger", 0.0)) > 0.55:
		return "Le conseil a tranché. " + body
	if float(context.get("fear", 0.0)) > 0.45 and context.get("kind") in ["peace", "request"]:
		return "Nos gens sont inquiets. " + body
	if float(context.get("prudence", 0.5)) >= 0.5:
		var greetings: Array = SALUTES.get(context.get("faction"), SALUTES["humains"])
		return greetings[posmod(variant, greetings.size())] + " " + body
	return body
