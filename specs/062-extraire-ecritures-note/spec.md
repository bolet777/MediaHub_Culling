# Feature Specification: Extraire la coordination des écritures de note

**Feature Branch**: `062-extraire-ecritures-note` (répertoire de spécification ; aucune branche créée)

**Created**: 2026-12-14

**Status**: Brouillon — spécification et plan en attente de validation

**Input**: Extraire d’`AppModel` la coordination des écritures directes de note vers un coordinateur dédié, tenu sur l’acteur principal, qui possède la file, les époques, les travaux et leur cycle de vie. Les autorisations, l’état visible et les interactions restent une façade de l’application. Aucune règle d’écriture, aucun format et aucun comportement visible ne changent.

**Références** : [audit de complexité](../../docs/06-audit-complexite-et-slices.md), [constitution](../../.specify/memory/constitution.md). Le patron de la slice 061 est examiné dans le plan ; il n’est pas recopié ici.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Retrouver le même parcours d’écriture de note (Priority: P1)

La personne note une photo, autorise le dossier si besoin, active les notes pour cette bibliothèque, puis voit la note écrite dans la copie prise en charge. Une seconde note, « Sans note », une restauration, un format refusé ou un fichier modifié entre-temps produisent le même résultat, le même diagnostic et le même enregistrement qu’aujourd’hui.

**Why this priority**: l’extraction n’a de valeur que si la note locale, la note lue et l’état d’écriture restent les mêmes faits distincts, et si les fichiers aboutissent au même contenu.

**Independent Test**: sur des copies temporaires, enchaîner une autorisation, une activation, deux notes, un effacement, une restauration et un refus ; comparer les octets, les enregistrements et les messages au comportement actuel.

**Acceptance Scenarios**:

1. **Given** une copie prise en charge et les notes non encore activées, **When** la personne pose une note, **Then** rien n’est écrit avant l’autorisation du dossier et l’accord distinct des notes, et la note locale reste en place si elle refuse.
2. **Given** les notes déjà activées, **When** la personne change la note, **Then** la dernière intention est celle qui est écrite, sans nouvelle confirmation du dossier.
3. **Given** une note déjà vérifiée dans le fichier, **When** la personne demande de la restaurer, **Then** la copie revient aux octets sauvegardés selon les règles actuelles, ou la restauration est refusée si le fichier a changé entre-temps.
4. **Given** un format non pris en charge, un accès refusé ou une structure refusée, **When** la personne note, **Then** le fichier reste intact, la note locale demeure, et l’échec n’est pas présenté comme une note écrite.
5. **Given** une photo ouverte, sélectionnée ou simplement affichée, **When** aucune intention explicite de note n’est posée, **Then** aucun fichier n’est modifié.

---

### User Story 2 - Garder l’ordre, l’abandon et la bibliothèque quittée (Priority: P1)

La personne peut noter deux fois rapidement, désactiver les notes avant qu’un remplacement commence, changer de bibliothèque pendant qu’une écriture attend, ou recevoir un résultat tardif. L’intention la plus récente n’est pas écrasée par un résultat ancien. Désactiver abandonne seulement le travail dont le remplacement n’a pas commencé. Changer de bibliothèque ne réassigne pas cette intention à la bibliothèque affichée ensuite.

**Why this priority**: déplacer la file et la tâche ne doit ni réordonner les intentions, ni défaire un remplacement déjà fait, ni appliquer le résultat d’une photo à une autre bibliothèque.

**Independent Test**: retenir le remplacement, poser une seconde note, désactiver, relâcher le remplacement, puis répéter avec deux bibliothèques temporaires dont la première a une portée active et une écriture encore en attente.

**Acceptance Scenarios**:

1. **Given** une écriture retenue avant le remplacement, **When** la personne note une autre valeur, **Then** le remplacement déjà engagé va au bout et la dernière intention le suit, sans être remplacée par le résultat de la première.
2. **Given** une écriture retenue avant le remplacement, **When** la personne désactive les notes, **Then** ce remplacement n’a pas lieu, les octets déjà remplacés auparavant restent, la note locale demeure, et aucune reprise n’écrit tant que les notes restent désactivées.
3. **Given** une époque avancée par un abandon, un groupe ou son annulation, **When** le résultat de l’intention précédente arrive, **Then** il ne change ni la note locale, ni l’enregistrement, ni une intention plus récente.
4. **Given** une portée active et une écriture de note en attente dans une bibliothèque, **When** la personne en affiche une autre, **Then** les fichiers et les notes affichées de la nouvelle bibliothèque ne reçoivent pas cette intention, l’enregistrement reste celui de la photo d’origine, et le changement de bibliothèque n’équivaut pas à désactiver les notes.
5. **Given** un couple, **When** une note de groupe se termine, **Then** le bilan reste détaillé par membre, avec les mêmes réussites, refus et fichiers non pris en charge.

---

### User Story 3 - Laisser à l’application l’état visible et les autorisations (Priority: P2)

Les commandes, les messages, l’accord des notes, le signet et les indicateurs d’écriture restent ceux de l’application. La file, les époques, la tâche de drainage et le travail en attente ou en cours ont un seul propriétaire, le coordinateur. Les vues ne dépendent pas de ce coordinateur.

**Why this priority**: déplacer seulement des déclarations laisserait `AppModel` responsable de la boucle de drainage. Faire observer le coordinateur par les vues déplacerait aussi l’état visible, ce que cette slice ne demande pas.

**Independent Test**: vérifier que les indicateurs « en cours » et « en attente », les menus d’activation et les messages passent encore par l’application, et que la boucle de drainage et l’état interne de la file n’ont plus `AppModel` pour propriétaire.

**Acceptance Scenarios**:

1. **Given** une écriture en attente ou en cours, **When** l’interface interroge l’état visible, **Then** elle l’obtient de l’application, avec la même signification qu’aujourd’hui.
2. **Given** le menu des notes, le choix du dossier ou une reprise, **When** la personne l’utilise, **Then** l’application conserve ces interactions et transmet au coordinateur une intention déjà figée.
3. **Given** la fermeture de l’application, **When** une tâche d’écriture est encore active, **Then** le coordinateur annule cette tâche et abandonne la file qu’il possède.
4. **Given** l’extraction terminée, **When** on cherche la boucle de drainage et l’état interne de la file, **Then** ils appartiennent au coordinateur, et les accès privés de l’application n’ont pas été élargis en bloc pour cela.

### Edge Cases

- Deux notes rapides sur la même photo : une seule intention attend, la dernière ; une autre photo garde la sienne.
- La même valeur est déjà en attente ou déjà en cours : aucune seconde écriture n’est ajoutée.
- Le remplacement a déjà commencé quand les notes sont désactivées : les octets remplacés ne sont pas défaits par cette désactivation.
- Une restauration retire une écriture pas commencée ; elle restaure ensuite une sauvegarde vérifiée, y compris si une écriture est déjà en cours.
- Un fichier change pendant l’attente : les nouveaux octets restent, la note locale aussi, et l’intention suivante ne reprend pas ce fichier comme s’il avait été produit par l’écriture.
- Une écriture réussie peut mettre à jour l’identité d’une intention encore en attente pour la même photo ; une identité différente n’est pas reprise.
- Un groupe avance l’époque des photos concernées avant de déposer la nouvelle intention. Une note seule, sur une photo, ne le fait pas.
- L’annulation d’un groupe de notes abandonne le travail pas commencé et ne réécrit pas un fichier devenu différent.
- Le signet d’écriture peut exister sans l’accord des notes. L’accord des décisions et celui des mots-clés ne changent pas quand les notes sont activées ou désactivées.
- Une décision écrite par l’application entre l’intention et le remplacement n’est pas traitée comme une modification externe de la note.
- Changer de portée ou de bibliothèque ne déclenche pas une écriture et ne déplace pas l’intention vers la sélection affichée ensuite.
- L’application s’arrête avec une file non vide.
- Un couple mélange un fichier pris en charge, un fichier refusé et un fichier absent : chaque membre garde son issue.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** : Les commandes, libellés, diagnostics, indicateurs d’écriture et enregistrements de note DOIVENT rester identiques.
- **FR-002** : La note locale, la note lue et l’état d’écriture du fichier DOIVENT rester trois faits distincts. L’état d’écriture ne remplace pas la note locale.
- **FR-003** : Le signet d’écriture et l’accord d’écriture des notes DOIVENT rester distincts. Les accords des notes, des décisions et des mots-clés DOIVENT rester indépendants.
- **FR-004** : Une observation, une ouverture, une actualisation ou une sélection NE DOIVENT PAS déclencher d’écriture de note.
- **FR-005** : Le travail fichier d’une note DOIT rester sérialisé avec les autres travaux fichier et hors du thread d’interface. Une file longue DOIT laisser l’application accepter une intention suivante.
- **FR-006** : Chaque photo a au plus une intention de note en attente. La dernière remplace la précédente tant que le remplacement n’a pas commencé. Le remplacement commencé va au bout.
- **FR-007** : Une intention plus récente NE DOIT PAS être écrasée par le résultat d’une intention plus ancienne. Une époque avancée par un abandon, un groupe ou son annulation rend le résultat précédent sans effet sur la note locale, l’enregistrement et l’intention suivante.
- **FR-008** : Désactiver les notes abandonne seulement les travaux dont le remplacement n’a pas commencé. Les notes déjà présentes dans les fichiers restent. Aucune reprise n’écrit tant que l’accord des notes est retiré.
- **FR-009** : Le droit capturé dans une intention NE DOIT PAS survivre à un retrait de l’accord des notes intervenu avant le remplacement.
- **FR-010** : Le changement externe, la sauvegarde, le remplacement, la relecture et la restauration DOIVENT conserver leurs règles actuelles, y compris le refus de restaurer par-dessus un fichier changé ailleurs.
- **FR-011** : Le bilan d’une note de couple ou de groupe DOIT rester détaillé par membre. Les règles de note, de groupe, de couple et d’annulation NE DOIVENT PAS changer.
- **FR-012** : Changer la bibliothèque affichée, avec une portée active et une écriture de note en attente, NE DOIT PAS réassigner cette intention à la nouvelle bibliothèque, NI modifier les fichiers de celle-ci, NI présenter son résultat comme la note ou l’état d’écriture de la sélection affichée ensuite. Ce changement NE DOIT PAS être traité comme une désactivation des notes : le travail déjà accepté pour la photo d’origine conserve cette photo.
- **FR-013** : Un coordinateur tenu sur l’acteur principal DOIT posséder réellement la file, les époques des notes, le travail en attente ou en cours, la tâche de drainage et leur cycle de vie.
- **FR-014** : `AppModel` NE DOIT PLUS posséder la boucle de drainage ni l’état interne de la file. Il PEUT conserver la façade des autorisations, de l’état visible et des interactions, et il applique les conséquences visibles et catalogue des résultats.
- **FR-015** : Une intention remise au coordinateur DOIT être immuable et capturer l’identité de la photo et du fichier, la valeur demandée, le droit considéré et l’époque. Le résultat rendu DOIT distinguer le succès, le refus, le diagnostic et l’identité produite lorsqu’une intention suivante de la même photo doit la reprendre.
- **FR-016** : Les dépendances du coordinateur DOIVENT être injectées explicitement. Le coordinateur NE DOIT PAS dépendre des vues, NI lire ou modifier l’état privé de l’application, NI présenter de dialogue.
- **FR-017** : Une extension ou une séparation en fichiers qui laisse la file, les époques ou la boucle à `AppModel` NE satisfait PAS cette slice.
- **FR-018** : L’extraction NE DOIT PAS élargir en bloc les accès privés, ajouter d’API publique, NI introduire d’abstraction générique d’écriture de métadonnées.
- **FR-019** : `RatingFileWrite`, les formats, les champs écrits, les écritures de décisions et les écritures de mots-clés NE DOIVENT PAS changer.
- **FR-020** : Aucun original, sidecar, fichier `.mediahub/` ou catalogue externe NE DOIT être créé, modifié, déplacé, renommé ni supprimé. Les essais utilisent des données synthétiques ou des copies temporaires.
- **FR-021** : Les assertions métier des suites existantes d’écriture de note, d’activation, de fraîcheur, de groupe, de couple et de protection des fichiers DOIVENT être préservées. Une assertion ne change que pour viser le nouveau propriétaire d’un état, sans affaiblir le comportement vérifié.
- **FR-022** : Une caractérisation « portée active + écriture de note en attente + changement de bibliothèque » DOIT être ajoutée. Les intentions rapides, la désactivation avant remplacement, le résultat périmé, le refus et la restauration DOIVENT rester couverts, par les essais existants lorsqu’ils suffisent.
- **FR-023** : L’application DOIT rester compilable et utilisable après chaque étape d’extraction. À la clôture, une compilation et une passe complète sont prévues ; elles ne sont répétées qu’après un échec ou une modification.
- **FR-024** : Aucun texte visible nouveau n’est introduit. Les messages existants restent ceux du catalogue de localisation.

### Key Entities

- **Intention de note** : valeur figée au geste, avec l’identité de la photo, l’identité légère du fichier, la bibliothèque, le droit considéré et l’époque. Elle ne change plus après son dépôt.
- **File de notes** : au plus une intention en attente par photo, et au plus un travail en cours. La restauration en attente n’est pas retirée par l’abandon d’une écriture pas commencée.
- **Époque de note** : compteur par photo. Une nouvelle note seule ne l’avance pas. Un abandon, un groupe ou son annulation l’avancent.
- **Résultat d’écriture** : succès, abandon avant remplacement, ou refus, avec le diagnostic éventuel et l’identité de fichier produite par cette écriture lorsqu’elle existe.
- **Façade d’application** : accord des notes, signet, messages, indicateurs visibles, bilans de groupe ou de couple, et enregistrements. Elle prépare l’intention et applique le résultat ; elle ne draine pas la file.
- **Note locale, note lue, état d’écriture** : trois faits déjà distincts, conservés tels quels.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** : Les suites `FileWriteModelTests`, `NotesWriteActivationTests`, `FileWriteFreshnessTests`, les suites de groupe et de couple concernées, et les suites de protection des fichiers conservent 100 % de leurs assertions métier et passent sur des données temporaires.
- **SC-002** : Dans la caractérisation « portée active + écriture en attente + changement de bibliothèque », zéro fichier de la nouvelle bibliothèque est modifié par l’intention précédente, zéro note affichée de cette bibliothèque est remplacée par elle, et l’enregistrement produit reste celui de la photo d’origine.
- **SC-003** : Deux notes rapides sur la même copie laissent le fichier sur la dernière valeur demandée. Un résultat de la première valeur ne remplace ni cette dernière valeur, ni la note locale correspondante.
- **SC-004** : Désactiver les notes avant le second remplacement laisse 100 % des octets d’avant ce remplacement, conserve la note locale, et ne produit aucune reprise tant que les notes restent désactivées.
- **SC-005** : Pendant une file retenue, une intention suivante est acceptée, et le thread qui remplace le fichier n’est pas le thread d’interface.
- **SC-006** : Les vues ont zéro dépendance au coordinateur pour l’état des notes. `AppModel` a zéro boucle de drainage et zéro état interne de la file de notes.
- **SC-007** : Les trois contrôles manuels, sur copies temporaires seulement, se terminent sans écart visible : deux notes rapides, désactivation avant le second remplacement, refus avec copie intacte.
- **SC-008** : La compilation de clôture et l’unique passe complète prévues par la constitution réussissent, sans lecture ni modification d’un original personnel.

## Assumptions

- Le comportement de référence est celui déjà livré pour les notes directes, y compris l’activation distincte, la restauration, les refus et les bilans de couple. Cette slice ne le corrige pas et ne le simplifie pas.
- Le coordinateur reste dans la couche application. Le catalogue, les règles de note et le composant qui écrit les octets ne changent pas de rôle.
- Changer de bibliothèque laisse aboutir le travail déjà accepté pour sa photo d’origine. Ce n’est pas la remise à zéro utilisée par la session de rapprochement.
- Les indicateurs visibles restent publiés par l’application. Le coordinateur n’est pas observé par les vues.
- Les écritures de décisions et de mots-clés conservent leurs files et leurs accords. Aucune unification n’est préparée.
- Aucun gain de vitesse n’est revendiqué. La réactivité demandée est l’absence de remplacement de fichier sur le thread d’interface.
- Les mesures de publication de l’interface et le découpage des autres responsabilités d’`AppModel` restent hors de cette slice.
