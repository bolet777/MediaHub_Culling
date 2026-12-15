# Contrat — écriture de note (slice 069)

Surface publique inchangée (`RatingFileWrite.ecrire`, `observer`, `relectureApplication`, `restaurer`, `verifierReprise`, `extensionEcrivable` et types associés).

Contrat interne de la transaction :

```swift
enum NoteFileTransaction {
    static func sauvegardeHorsPhoto(_ dossier: URL, photo: URL) -> Bool
    static func executer(
        au url: URL, original: Data, nouveau: Data, format: FormatEcriture,
        sauvegardeDans dossier: URL,
        journal: ((URL, Data) throws -> Void)?, noterTemporaire: ((URL) throws -> Void)?,
        injection: InjectionEcriture,
        constater: (Data) -> ConstatPreservation
    ) -> BilanEcriture
    static func restaurer(au:sauvegarde:octetsAttendus:noterTemporaire:) -> EtatEcriture
}
```

- `constater` reçoit les octets relus après remplacement ; il est appelé une seule fois, après l'injection `pendantRelecture`.
- La transaction ne restaure que si une lecture fraîche retrouve exactement les octets qu'elle a écrits.
