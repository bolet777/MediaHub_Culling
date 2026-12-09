import CoreML
import Foundation

/// Mesure jetable de l'étape 2. Ce n'est pas l'outil Swift de l'étape 3.
/// MLComputePlan anticipe l'appareil de chaque opération. Il ne dit pas
/// lequel a exécuté une inférence donnée.

struct Compte: Codable {
    var cpu: Int = 0
    var gpu: Int = 0
    var neuralEngine: Int = 0
    var autre: Int = 0
    var sansPlan: Int = 0
    var exemplesAutres: [String] = []
}

struct Serie: Codable {
    var n: Int
    var mediane_ms: Double
    var p95_ms: Double
    var minimum_ms: Double
    var maximum_ms: Double
}

struct Rapport: Codable {
    var mode: String
    var modele: String
    var unites_demandees: String
    var chargement_ms: Double?
    var premiere_inference_ms: Double?
    var chaud: Serie?
    var passage_ms: Double?
    var images_par_seconde: Double?
    var textes_par_seconde: Double?
    var empreinte_depart: UInt64
    var empreinte_apres_chargement: UInt64?
    var empreinte_apres_inference: UInt64?
    var empreinte_deux_modeles: UInt64?
    var plan: Compte?
    var note: String
}

struct Temps {
    var premiere: Double
    var chaud: Serie
    var passage: Double
}

@main
struct PlanCalcul {
    static func main() async {
        do {
            let rapport = try await executer()
            let donnees = try JSONEncoder().encode(rapport)
            guard let texte = String(data: donnees, encoding: .utf8) else {
                throw NSError(domain: "PlanCalcul", code: 2)
            }
            let sortie = URL(fileURLWithPath: argument("sortie", defaut: "-"))
            if sortie.path == "-" {
                print(texte)
            } else {
                try texte.write(to: sortie, atomically: true, encoding: .utf8)
                print(sortie.path)
            }
        } catch {
            fputs("erreur: \(error)\n", stderr)
            Foundation.exit(1)
        }
    }

    static func executer() async throws -> Rapport {
        let mode = argument("mode", defaut: "plan")
        let unites = argument("unites", defaut: "all")
        let modeleURL = URL(fileURLWithPath: argument("modele"))
        var rapport = Rapport(
            mode: mode,
            modele: modeleURL.path,
            unites_demandees: unites,
            empreinte_depart: empreinte(),
            note: "MLComputePlan décrit l'appareil anticipé pour chaque opération. Ce n'est pas une mesure de l'appareil réellement utilisé pendant prediction."
        )
        let config = configuration(unites)
        if mode == "plan" || mode == "bench-image" || mode == "bench-texte" {
            rapport.plan = try await plan(modeleURL, config)
        }
        if mode == "memoire" {
            let second = URL(fileURLWithPath: argument("second"))
            let depart = empreinte()
            let horloge = ContinuousClock()
            let debut = horloge.now
            let premier = try MLModel(contentsOf: modeleURL, configuration: config)
            let apresPremier = empreinte()
            let secondModele = try MLModel(contentsOf: second, configuration: config)
            rapport.empreinte_depart = depart
            rapport.empreinte_apres_chargement = apresPremier
            rapport.empreinte_deux_modeles = empreinte()
            rapport.chargement_ms = millisecondes(depuis: debut, horloge: horloge)
            withExtendedLifetime(premier) {}
            withExtendedLifetime(secondModele) {}
            return rapport
        }
        if mode == "plan" {
            return rapport
        }
        let horloge = ContinuousClock()
        let debut = horloge.now
        let modele = try MLModel(contentsOf: modeleURL, configuration: config)
        rapport.chargement_ms = millisecondes(depuis: debut, horloge: horloge)
        rapport.empreinte_apres_chargement = empreinte()
        let n = Int(argument("n")) ?? 1
        let temps: Temps
        if mode == "bench-image" {
            temps = try chronometrerImages(modele, URL(fileURLWithPath: argument("entree")), n)
            rapport.images_par_seconde = temps.passage > 0 ? Double(n) / (temps.passage / 1000) : nil
        } else if mode == "bench-texte" {
            temps = try chronometrerTextes(
                modele,
                URL(fileURLWithPath: argument("ids")),
                URL(fileURLWithPath: argument("masque")),
                n
            )
            rapport.textes_par_seconde = temps.passage > 0 ? Double(n) / (temps.passage / 1000) : nil
        } else {
            throw NSError(domain: "PlanCalcul", code: 1, userInfo: [NSLocalizedDescriptionKey: "mode inconnu \(mode)"])
        }
        rapport.premiere_inference_ms = temps.premiere
        rapport.chaud = temps.chaud
        rapport.passage_ms = temps.passage
        rapport.empreinte_apres_inference = empreinte()
        withExtendedLifetime(modele) {}
        return rapport
    }

    static func configuration(_ nom: String) -> MLModelConfiguration {
        let config = MLModelConfiguration()
        switch nom {
        case "all": config.computeUnits = .all
        case "cpuOnly": config.computeUnits = .cpuOnly
        case "cpuAndGPU": config.computeUnits = .cpuAndGPU
        case "cpuAndNeuralEngine": config.computeUnits = .cpuAndNeuralEngine
        default:
            fputs("unités inconnues \(nom)\n", stderr)
            Foundation.exit(2)
        }
        return config
    }

    static func plan(_ url: URL, _ config: MLModelConfiguration) async throws -> Compte {
        let plan = try await MLComputePlan.load(contentsOf: url, configuration: config)
        guard case .program(let programme) = plan.modelStructure else {
            throw NSError(domain: "PlanCalcul", code: 3, userInfo: [NSLocalizedDescriptionKey: "le modèle n'est pas un ML Program"])
        }
        guard let principale = programme.functions["main"] else {
            throw NSError(domain: "PlanCalcul", code: 4, userInfo: [NSLocalizedDescriptionKey: "fonction main absente"])
        }
        var compte = Compte()
        parcourir(principale.block, plan, &compte)
        return compte
    }

    static func parcourir(
        _ bloc: MLModelStructure.Program.Block,
        _ plan: MLComputePlan,
        _ compte: inout Compte
    ) {
        for operation in bloc.operations {
            if let usage = plan.deviceUsage(for: operation) {
                classer(usage.preferred, &compte)
            } else {
                compte.sansPlan += 1
            }
            for enfant in operation.blocks {
                parcourir(enfant, plan, &compte)
            }
        }
    }

    static func classer(_ appareil: MLComputeDevice, _ compte: inout Compte) {
        switch appareil {
        case .cpu:
            compte.cpu += 1
        case .gpu:
            compte.gpu += 1
        case .neuralEngine:
            compte.neuralEngine += 1
        @unknown default:
            compte.autre += 1
            let texte = String(describing: appareil)
            if compte.exemplesAutres.count < 8, !compte.exemplesAutres.contains(texte) {
                compte.exemplesAutres.append(texte)
            }
        }
    }

    static func chronometrerImages(_ modele: MLModel, _ fichier: URL, _ n: Int) throws -> Temps {
        let data = try Data(contentsOf: fichier)
        let taille = 3 * 256 * 256
        guard data.count >= n * taille * MemoryLayout<Float>.size else {
            throw NSError(domain: "PlanCalcul", code: 5, userInfo: [NSLocalizedDescriptionKey: "fichier image trop court"])
        }
        var echantillons: [Double] = []
        var premiere = 0.0
        let passageDebut = CFAbsoluteTimeGetCurrent()
        try data.withUnsafeBytes { brut in
            let base = brut.bindMemory(to: Float.self).baseAddress!
            for indice in 0..<n {
                let debut = CFAbsoluteTimeGetCurrent()
                let valeurs = try multiArrayImage(base.advanced(by: indice * taille), count: taille)
                let fournisseur = try MLDictionaryFeatureProvider(dictionary: [
                    "pixel_values": MLFeatureValue(multiArray: valeurs),
                ])
                let sortie = try modele.prediction(from: fournisseur)
                if sortie.featureValue(for: "embedding") == nil {
                    throw NSError(domain: "PlanCalcul", code: 6, userInfo: [NSLocalizedDescriptionKey: "sortie embedding absente"])
                }
                let duree = (CFAbsoluteTimeGetCurrent() - debut) * 1000
                if indice == 0 { premiere = duree }
                echantillons.append(duree)
            }
        }
        let passage = (CFAbsoluteTimeGetCurrent() - passageDebut) * 1000
        let chaudListe = Array(echantillons.dropFirst())
        return Temps(premiere: premiere, chaud: serie(chaudListe.isEmpty ? echantillons : chaudListe), passage: passage)
    }

    static func chronometrerTextes(_ modele: MLModel, _ idsURL: URL, _ masqueURL: URL, _ n: Int) throws -> Temps {
        let idsData = try Data(contentsOf: idsURL)
        let masqueData = try Data(contentsOf: masqueURL)
        let longueur = 64
        guard idsData.count >= n * longueur * MemoryLayout<Int32>.size,
              masqueData.count >= n * longueur * MemoryLayout<Int32>.size else {
            throw NSError(domain: "PlanCalcul", code: 7, userInfo: [NSLocalizedDescriptionKey: "fichier texte trop court"])
        }
        var echantillons: [Double] = []
        var premiere = 0.0
        let passageDebut = CFAbsoluteTimeGetCurrent()
        try idsData.withUnsafeBytes { idsBrut in
            try masqueData.withUnsafeBytes { masqueBrut in
                let ids = idsBrut.bindMemory(to: Int32.self).baseAddress!
                let masque = masqueBrut.bindMemory(to: Int32.self).baseAddress!
                for indice in 0..<n {
                    let debut = CFAbsoluteTimeGetCurrent()
                    let identifiants = try multiArrayInt(ids.advanced(by: indice * longueur), count: longueur)
                    let attention = try multiArrayInt(masque.advanced(by: indice * longueur), count: longueur)
                    let fournisseur = try MLDictionaryFeatureProvider(dictionary: [
                        "input_ids": MLFeatureValue(multiArray: identifiants),
                        "attention_mask": MLFeatureValue(multiArray: attention),
                    ])
                    let sortie = try modele.prediction(from: fournisseur)
                    if sortie.featureValue(for: "embedding") == nil {
                        throw NSError(domain: "PlanCalcul", code: 6, userInfo: [NSLocalizedDescriptionKey: "sortie embedding absente"])
                    }
                    let duree = (CFAbsoluteTimeGetCurrent() - debut) * 1000
                    if indice == 0 { premiere = duree }
                    echantillons.append(duree)
                }
            }
        }
        let passage = (CFAbsoluteTimeGetCurrent() - passageDebut) * 1000
        let chaudListe = Array(echantillons.dropFirst())
        return Temps(premiere: premiere, chaud: serie(chaudListe.isEmpty ? echantillons : chaudListe), passage: passage)
    }

    static func multiArrayImage(_ src: UnsafePointer<Float>, count: Int) throws -> MLMultiArray {
        let array = try MLMultiArray(shape: [1, 3, 256, 256], dataType: .float32)
        let strides = array.strides.map { $0.intValue }
        if strides == [3 * 256 * 256, 256 * 256, 256, 1] {
            array.dataPointer.copyMemory(from: src, byteCount: count * MemoryLayout<Float>.size)
            return array
        }
        var i = 0
        for c in 0..<3 {
            for y in 0..<256 {
                for x in 0..<256 {
                    let offset = c * strides[1] + y * strides[2] + x * strides[3]
                    array.dataPointer.advanced(by: offset * MemoryLayout<Float>.size)
                        .assumingMemoryBound(to: Float.self).pointee = src[i]
                    i += 1
                }
            }
        }
        return array
    }

    static func multiArrayInt(_ src: UnsafePointer<Int32>, count: Int) throws -> MLMultiArray {
        let array = try MLMultiArray(shape: [1, 64], dataType: .int32)
        let strides = array.strides.map { $0.intValue }
        if strides == [64, 1] {
            array.dataPointer.copyMemory(from: src, byteCount: count * MemoryLayout<Int32>.size)
            return array
        }
        for i in 0..<count {
            let offset = i * strides[1]
            array.dataPointer.advanced(by: offset * MemoryLayout<Int32>.size)
                .assumingMemoryBound(to: Int32.self).pointee = src[i]
        }
        return array
    }

    static func serie(_ valeurs: [Double]) -> Serie {
        let tries = valeurs.sorted()
        let n = tries.count
        let mediane: Double
        if n == 0 {
            mediane = 0
        } else if n % 2 == 0 {
            mediane = (tries[n / 2 - 1] + tries[n / 2]) / 2
        } else {
            mediane = tries[n / 2]
        }
        let indiceP95 = n == 0 ? 0 : max(0, Int(ceil(0.95 * Double(n))) - 1)
        return Serie(
            n: n,
            mediane_ms: mediane,
            p95_ms: n == 0 ? 0 : tries[indiceP95],
            minimum_ms: tries.first ?? 0,
            maximum_ms: tries.last ?? 0
        )
    }

    static func empreinte() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let resultat = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return resultat == KERN_SUCCESS ? info.phys_footprint : 0
    }

    static func millisecondes(depuis debut: ContinuousClock.Instant, horloge: ContinuousClock) -> Double {
        let duree = debut.duration(to: horloge.now)
        return Double(duree.components.seconds) * 1000 + Double(duree.components.attoseconds) / 1e15
    }

    static func argument(_ nom: String, defaut: String? = nil) -> String {
        let args = CommandLine.arguments
        let cle = "--" + nom
        if let index = args.firstIndex(of: cle), index + 1 < args.count {
            return args[index + 1]
        }
        if let defaut {
            return defaut
        }
        fputs("argument manquant \(cle)\n", stderr)
        Foundation.exit(2)
    }
}
