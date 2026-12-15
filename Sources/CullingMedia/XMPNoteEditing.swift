import Foundation

// Analyse et édition XMP de la note, partagées par JPEG, TIFF, PNG et mots-clés (slice 069).
// Aucun accès disque, aucune connaissance des segments JPEG.

struct ChampNote {
    enum Role { case xmp, microsoft, acdsee, bloque }
    var role: Role
    var valeur: String
}

func champsDeNote(_ texte: String) throws -> [ChampNote] {
    try analyser(texte).champs
}

/// Le rôle vient de l'URI en portée, pas du nom du préfixe.
private func role(nom: String, uri: String?) -> ChampNote.Role? {
    if nom.caseInsensitiveCompare("RatingPercent") == .orderedSame { return .bloque }
    guard nom.caseInsensitiveCompare("rating") == .orderedSame else { return nil }
    guard let uri else { return .bloque }
    if estEspaceNoteXMP(uri) { return .xmp }
    if estEspaceMicrosoft(uri) { return .microsoft }
    if estEspaceACDSee(uri) { return .acdsee }
    return .bloque
}

func retirerChampsDeNote(_ texte: String) -> String {
    var resultat = texte
    let motifs = [
        "<([A-Za-z0-9]+):(RatingPercent|Rating|rating)([^>]*)>([^<]*)</\\1:\\2>",
        "<([A-Za-z0-9]+):(RatingPercent|Rating|rating)([^>]*)/>",
        "\\s([A-Za-z0-9]+):(RatingPercent|Rating|rating)=([\"'])[^\"']*\\3",
    ]
    for motif in motifs {
        guard let expression = try? NSRegularExpression(pattern: motif) else { continue }
        let ns = resultat as NSString
        resultat = expression.stringByReplacingMatches(
            in: resultat, range: NSRange(location: 0, length: ns.length), withTemplate: ""
        )
    }
    return resultat
}

private let espaceNoteXMP = "http://ns.adobe.com/xap/1.0/"
private let espaceRDF = "http://www.w3.org/1999/02/22-rdf-syntax-ns#"
private let espaceACDSee = "http://ns.acdsee.com/iptc/1.0/"

private func estMemeEspace(_ uri: String, _ attendu: String) -> Bool {
    let sans = attendu.hasSuffix("/") ? String(attendu.dropLast()) : attendu
    return uri == sans || uri == sans + "/"
}

private func estEspaceNoteXMP(_ uri: String) -> Bool { estMemeEspace(uri, espaceNoteXMP) }
private func estEspaceMicrosoft(_ uri: String) -> Bool { estMemeEspace(uri, espaceMicrosoftPhoto) }
private func estEspaceACDSee(_ uri: String) -> Bool { estMemeEspace(uri, espaceACDSee) }
private func estEspaceRDF(_ uri: String) -> Bool { uri == espaceRDF }

private struct PorteeXML {
    var prefixes: [String: String] = [:]
    var defaut = ""

    func enEntrant(_ declarations: [(prefixe: String?, uri: String)]) -> PorteeXML {
        var copie = self
        for declaration in declarations {
            if let prefixe = declaration.prefixe { copie.prefixes[prefixe] = declaration.uri }
            else { copie.defaut = declaration.uri }
        }
        return copie
    }

    func uri(duPrefixe prefixe: String) -> String? { prefixes[prefixe] }

    func uri(element prefixe: String?) -> String {
        if let prefixe { return prefixes[prefixe] ?? "" }
        return defaut
    }
}

private struct DescriptionXMP {
    var nom: String
    var finOuverture: String.Index
    var autofermante: Bool
    var declarationLocale: Bool
    var prefixeLocal: String?
    var contientNote: Bool
    var debut: String.Index
    var fin: String.Index
    var portee: PorteeXML
    var porteuse: Bool
    var coquille: Bool
}

private struct AnalyseXMP {
    var champs: [ChampNote] = []
    var descriptions: [DescriptionXMP] = []
    var finRDF: String.Index?
    var prefixeRDF = ""
    var porteeRDF = PorteeXML()
}

private struct CadreXML {
    var description: Int?
    var rdf: Bool
    var portee: PorteeXML
    var note: (role: ChampNote.Role, debut: String.Index)?
}

private func analyser(_ texte: String) throws -> AnalyseXMP {
    var resultat = AnalyseXMP()
    var pile: [CadreXML] = []
    var portee = PorteeXML()
    var index = texte.startIndex
    while index < texte.endIndex {
        guard let crochet = texte[index...].firstIndex(of: "<") else { break }
        let suivant = texte.index(after: crochet)
        guard suivant < texte.endIndex else { throw EcritureFailure.unreadable }
        let marque = texte[suivant]
        if marque == "?" || marque == "!" {
            index = try finSpecifique(texte, depuis: suivant)
            continue
        }
        if marque == "/" {
            guard let fin = finDeBalise(dans: texte, depuis: suivant) else { throw EcritureFailure.unreadable }
            if let cadre = pile.popLast() {
                if let numero = cadre.description {
                    resultat.descriptions[numero].fin = fin
                    let contenu = texte[resultat.descriptions[numero].finOuverture ..< crochet]
                    resultat.descriptions[numero].porteuse = resultat.descriptions[numero].coquille
                        && !contenu.contains("<")
                        && contenu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                }
                if cadre.rdf { resultat.finRDF = crochet }
                if let note = cadre.note {
                    let brut = texte[note.debut ..< crochet]
                    let valeur = brut.contains("<") ? "invalide" : brut.trimmingCharacters(in: .whitespacesAndNewlines)
                    resultat.champs.append(ChampNote(role: brut.contains("<") ? .bloque : note.role, valeur: valeur))
                    if note.role == .xmp, let numero = pile.last(where: { $0.description != nil })?.description {
                        resultat.descriptions[numero].contientNote = true
                    }
                }
            }
            portee = pile.last?.portee ?? PorteeXML()
            index = fin
            continue
        }
        guard let balise = lireBalise(dans: texte, depuis: crochet) else { throw EcritureFailure.unreadable }
        let interieure = portee.enEntrant(balise.declarations)
        let uriElement = interieure.uri(element: balise.nom.prefixe)
        let coquille = coquilleDeNote(balise, portee: interieure)
        let nomQualifie = balise.nom.prefixe.map { "\($0):\(balise.nom.local)" } ?? balise.nom.local
        let estDescription = balise.nom.local == "Description" && estEspaceRDF(uriElement)
        let estRDF = balise.nom.local == "RDF" && estEspaceRDF(uriElement)
        var contientNote = false
        for attribut in balise.attributs {
            guard let role = role(nom: attribut.nom, uri: interieure.uri(duPrefixe: attribut.prefixe)) else { continue }
            resultat.champs.append(ChampNote(role: role, valeur: attribut.valeur))
            if role == .xmp { contientNote = true }
        }
        if estRDF {
            resultat.prefixeRDF = balise.nom.prefixe ?? ""
            resultat.porteeRDF = interieure
        }
        if estDescription {
            let locale = balise.declarations.first { $0.prefixe != nil && estEspaceNoteXMP($0.uri) }
            resultat.descriptions.append(DescriptionXMP(
                nom: nomQualifie, finOuverture: balise.fin, autofermante: balise.vide,
                declarationLocale: locale != nil, prefixeLocal: locale?.prefixe, contientNote: contientNote,
                debut: crochet, fin: balise.fin, portee: interieure,
                porteuse: balise.vide && coquille && !contientNote, coquille: coquille
            ))
        } else if let role = role(nom: balise.nom.local, uri: uriElement) {
            if balise.vide {
                resultat.champs.append(ChampNote(role: role, valeur: ""))
                if role == .xmp, let numero = pile.last(where: { $0.description != nil })?.description {
                    resultat.descriptions[numero].contientNote = true
                }
            } else {
                pile.append(CadreXML(description: nil, rdf: false, portee: interieure, note: (role, balise.fin)))
                portee = interieure
                index = balise.fin
                continue
            }
        }
        if !balise.vide, estDescription || estRDF || (!estDescription && role(nom: balise.nom.local, uri: uriElement) == nil) {
            let numero = estDescription ? resultat.descriptions.count - 1 : nil
            pile.append(CadreXML(description: numero, rdf: estRDF, portee: interieure, note: nil))
            portee = interieure
        }
        index = balise.fin
    }
    return resultat
}

private struct BaliseXML {
    var nom: (prefixe: String?, local: String)
    var declarations: [(prefixe: String?, uri: String)]
    var attributs: [(prefixe: String, nom: String, valeur: String)]
    var fin: String.Index
    var vide: Bool
}

private func lireBalise(dans texte: String, depuis crochet: String.Index) -> BaliseXML? {
    var index = texte.index(after: crochet)
    guard let nom = lireNom(dans: texte, index: &index) else { return nil }
    var declarations: [(prefixe: String?, uri: String)] = []
    var attributs: [(prefixe: String, nom: String, valeur: String)] = []
    while index < texte.endIndex {
        while index < texte.endIndex, texte[index].isWhitespace { index = texte.index(after: index) }
        guard index < texte.endIndex else { return nil }
        if texte[index] == "/" {
            let apres = texte.index(after: index)
            guard apres < texte.endIndex, texte[apres] == ">" else { return nil }
            return BaliseXML(nom: nom, declarations: declarations, attributs: attributs, fin: texte.index(after: apres), vide: true)
        }
        if texte[index] == ">" {
            return BaliseXML(nom: nom, declarations: declarations, attributs: attributs, fin: texte.index(after: index), vide: false)
        }
        guard let attribut = lireNom(dans: texte, index: &index) else { return nil }
        while index < texte.endIndex, texte[index].isWhitespace { index = texte.index(after: index) }
        guard index < texte.endIndex, texte[index] == "=" else { return nil }
        index = texte.index(after: index)
        while index < texte.endIndex, texte[index].isWhitespace { index = texte.index(after: index) }
        guard index < texte.endIndex else { return nil }
        let guillemet = texte[index]
        guard guillemet == "\"" || guillemet == "'" else { return nil }
        index = texte.index(after: index)
        guard let ferme = texte[index...].firstIndex(of: guillemet) else { return nil }
        let valeur = String(texte[index ..< ferme])
        index = texte.index(after: ferme)
        if attribut.local == "xmlns", attribut.prefixe == nil {
            declarations.append((nil, valeur))
        } else if attribut.prefixe == "xmlns" {
            declarations.append((attribut.local, valeur))
        } else if let prefixe = attribut.prefixe {
            attributs.append((prefixe, attribut.local, valeur))
        }
    }
    return nil
}

private func lireJeton(dans texte: String, index: inout String.Index) -> String? {
    guard index < texte.endIndex, texte[index].isLetter || texte[index] == "_" else { return nil }
    let debut = index
    index = texte.index(after: index)
    while index < texte.endIndex {
        let caractere = texte[index]
        if caractere.isLetter || caractere.isNumber || caractere == "_" || caractere == "-" || caractere == "." {
            index = texte.index(after: index)
        } else { break }
    }
    let lu = String(texte[debut ..< index])
    return lu.isEmpty ? nil : lu
}

private func lireNom(dans texte: String, index: inout String.Index) -> (prefixe: String?, local: String)? {
    guard let premier = lireJeton(dans: texte, index: &index) else { return nil }
    if index < texte.endIndex, texte[index] == ":" {
        index = texte.index(after: index)
        guard let local = lireJeton(dans: texte, index: &index) else { return nil }
        return (premier, local)
    }
    return (nil, premier)
}

private func finSpecifique(_ texte: String, depuis suivant: String.Index) throws -> String.Index {
    if texte[suivant...].hasPrefix("!--") {
        guard let fin = texte.range(of: "-->", range: suivant ..< texte.endIndex) else { throw EcritureFailure.unreadable }
        return fin.upperBound
    }
    if texte[suivant...].hasPrefix("![CDATA[") {
        guard let fin = texte.range(of: "]]>", range: suivant ..< texte.endIndex) else { throw EcritureFailure.unreadable }
        return fin.upperBound
    }
    guard let fin = finDeBalise(dans: texte, depuis: suivant) else { throw EcritureFailure.unreadable }
    return fin
}

func insererNote(_ etoiles: Int, microsoft: Bool, acdsee: Bool, dans texte: String) throws -> String {
    let analyse = try analyser(texte)
    if let description = descriptionAppropriee(analyse.descriptions), let prefixe = description.prefixeLocal {
        let balises = "<\(prefixe):Rating>\(etoiles)</\(prefixe):Rating>"
            + controles(etoiles, microsoft: microsoft, acdsee: acdsee, portee: description.portee)
        var resultat = texte
        if description.autofermante {
            let barre = texte.index(description.finOuverture, offsetBy: -2)
            guard texte[barre] == "/" else { throw EcritureFailure.unreadable }
            let fermeture = ">\(balises)</\(description.nom)>"
            resultat.replaceSubrange(barre ..< description.finOuverture, with: fermeture)
        } else {
            resultat.insert(contentsOf: balises, at: description.finOuverture)
        }
        return resultat
    }
    guard let finRDF = analyse.finRDF else { throw EcritureFailure.unreadable }
    let prefixe = prefixeNote(analyse.porteeRDF)
    let nom = analyse.prefixeRDF.isEmpty ? "Description" : "\(analyse.prefixeRDF):Description"
    let bloc = "<\(nom) rdf:about=\"\" xmlns:\(prefixe)=\"\(espaceNoteXMP)\"><\(prefixe):Rating>\(etoiles)</\(prefixe):Rating>\(controles(etoiles, microsoft: microsoft, acdsee: acdsee, portee: analyse.porteeRDF))</\(nom)>"
    var resultat = texte
    resultat.insert(contentsOf: bloc, at: finRDF)
    return resultat
}

/// Description qui déclare elle-même l'URI de la note. À défaut, une description neuve porte cette déclaration.
private func descriptionAppropriee(_ descriptions: [DescriptionXMP]) -> DescriptionXMP? {
    let locales = descriptions.filter(\.declarationLocale)
    if let porteuse = locales.first(where: \.contientNote) { return porteuse }
    return locales.first
}

private func controles(_ etoiles: Int, microsoft: Bool, acdsee: Bool, portee: PorteeXML) -> String {
    var texte = ""
    if microsoft {
        texte += elementNote(
            nom: "Rating", valeur: "\(pourcentageMicrosoft(etoiles))", portee: portee,
            prefere: ["MicrosoftPhoto"], uri: espaceMicrosoftPhoto
        )
    }
    if acdsee {
        texte += elementNote(
            nom: "rating", valeur: "\(etoiles)", portee: portee,
            prefere: ["acdsee"], uri: "http://ns.acdsee.com/iptc/1.0/"
        )
    }
    return texte
}

private func elementNote(nom: String, valeur: String, portee: PorteeXML, prefere: [String], uri: String) -> String {
    if let prefixe = prefixeLie(uri, dans: portee, prefere: prefere) {
        return "<\(prefixe):\(nom)>\(valeur)</\(prefixe):\(nom)>"
    }
    let prefixe = prefixeLibre(prefere, dans: portee)
    return "<\(prefixe):\(nom) xmlns:\(prefixe)=\"\(uri)\">\(valeur)</\(prefixe):\(nom)>"
}

private func prefixeNote(_ portee: PorteeXML) -> String {
    if let lie = prefixeLie(espaceNoteXMP, dans: portee, prefere: ["xmp", "xap"]) { return lie }
    return prefixeLibre(["xmp", "xap", "note"], dans: portee)
}

private func prefixeLie(_ uri: String, dans portee: PorteeXML, prefere: [String]) -> String? {
    let lies = portee.prefixes.filter { estMemeEspace($0.value, uri) }.map(\.key)
    for nom in prefere where lies.contains(nom) { return nom }
    return lies.sorted().first
}

private func prefixeLibre(_ preferes: [String], dans portee: PorteeXML) -> String {
    for nom in preferes where portee.prefixes[nom] == nil { return nom }
    return "note"
}

private func finDeBalise(dans texte: String, depuis debut: String.Index) -> String.Index? {
    var guillemet: Character?
    var index = debut
    while index < texte.endIndex {
        let caractere = texte[index]
        if let ouvert = guillemet {
            if caractere == ouvert { guillemet = nil }
        } else if caractere == "\"" || caractere == "'" {
            guillemet = caractere
        } else if caractere == ">" {
            return texte.index(after: index)
        }
        index = texte.index(after: index)
    }
    return nil
}

/// URI du schéma Microsoft Photo 1.0, sans barre finale.
/// ExifTool l'enregistre ainsi (`XMP.pm`). Une barre finale est une URI incorrecte.
let espaceMicrosoftPhoto = "http://ns.microsoft.com/photo/1.0"

private func pourcentageMicrosoft(_ etoiles: Int) -> Int {
    switch etoiles {
    case 1: return 1
    case 2: return 25
    case 3: return 50
    case 4: return 75
    case 5: return 99
    default: return 0
    }
}

func normaliserPaquetEtranger(_ texte: String) -> String {
    if texte.isEmpty || texte == retirerChampsDeNote(paquetNote(1)) { return "" }
    let sans = retirerPorteuses(texte)
    if sans == retirerPorteuses(retirerChampsDeNote(paquetNote(1))) { return "" }
    return sans
}

/// Une description créée seulement pour porter la note ne compte pas comme métadonnée étrangère.
private func retirerPorteuses(_ texte: String) -> String {
    guard let porteuses = try? analyser(texte).descriptions.filter(\.porteuse), !porteuses.isEmpty else { return texte }
    var resultat = texte
    for description in porteuses.sorted(by: { $0.debut > $1.debut }) {
        guard description.debut < description.fin else { continue }
        resultat.removeSubrange(description.debut ..< description.fin)
    }
    return resultat
}

private func coquilleDeNote(_ balise: BaliseXML, portee: PorteeXML) -> Bool {
    let declarations = balise.declarations.allSatisfy { declaration in
        guard declaration.prefixe != nil else { return false }
        return estEspaceNoteXMP(declaration.uri) || estEspaceRDF(declaration.uri)
    }
    let attributs = balise.attributs.allSatisfy { attribut in
        attribut.nom == "about" && estEspaceRDF(portee.uri(duPrefixe: attribut.prefixe) ?? "")
    }
    return declarations && attributs && balise.declarations.contains { $0.prefixe != nil && estEspaceNoteXMP($0.uri) }
}

func paquetNote(_ etoiles: Int) -> String {
    """
    <?xpacket begin="" id="W5M0MpCehiHzreSzNTczkc9d"?>\
    <x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\
    <rdf:Description rdf:about="" xmlns:xmp="http://ns.adobe.com/xap/1.0/">\
    <xmp:Rating>\(etoiles)</xmp:Rating></rdf:Description></rdf:RDF></x:xmpmeta>\
    <?xpacket end="w"?>
    """
}
