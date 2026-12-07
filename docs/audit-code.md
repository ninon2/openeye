# Audit du code OpenEye (relecture du 05/12/2026)

Relecture ligne à ligne du Core, de l'app Mac et de l'app iPhone, faite par Claude à la demande de B. Ce document recense les failles trouvées, leur correction et ce qui reste non vérifié.

## 1. Périmètre et méthode

- **Relu en entier :** `OpenEyeCore` (crypto, appairage, journal, commandes, vidéo, codec), `MacSession`, `MacLink`, `MacIdentity`, `Keychain` (Mac), `JournalStore`, `Indicator`, `ParentSession`, `PhoneLink`, `ParentKey`.
- **Relu en partie :** `ScreenStreamer`, `VideoRenderer`, `OpenEyeIOSApp` (protection de l'aperçu multitâche et arrière-plan).
- **Non relu à fond :** les vues SwiftUI, `QRScannerView`, les fichiers de projet Xcode, la CI.
- **Méthode :** lecture du code, puis recoupement avec `docs/protocole.md`, `docs/stride.md` et les tests existants. Aucune exécution : la relecture a eu lieu sur une machine Linux, sans Swift ni Xcode.

**Mise à jour du 07/12 :** la première relecture portait sur `main`, qui ne contenait pas le travail du 27/11 (PR #12 à #15 fusionnées les unes dans les autres, pas dans `main`). Ce travail est maintenant fusionné dans la branche des correctifs, et le code caméra et mire a été relu : voir la section 3 bis.

**Limite importante :** rien de ce qui est décrit ici n'a été compilé ni exécuté. Chaque correctif doit être validé par ⌘U et par un essai sur simulateur avant fusion.

## 2. Résumé

| Réf. | Gravité | Sujet | État | Test automatique |
|---|---|---|---|---|
| A1 | Importante | Un paquet authentique mais inattendu désynchronise le compteur et tue la session | Corrigée | Oui (Core) |
| A2 | Importante | Keychain : l'ancienne valeur est supprimée avant l'écriture de la nouvelle | Corrigée | Non |
| A3 | Moyenne | Le Mac recrée en silence sa clé d'identité | Corrigée | Non |
| A4 | Moyenne | Le journal n'est pas écrit avant d'agir | Corrigée | Oui (Core) |
| A5 | Moyenne | Horodatage croissant exigé sur l'horloge murale | Corrigée | Oui (Core) |
| M1 | Mineure | Déni de service sur la connexion unique du Mac | Corrigée | Non |
| M2 | Mineure | L'iPhone invite n'importe quel appareil trouvé | Corrigée | Non |
| M3 | Mineure | Message trompeur quand l'horloge de l'iPhone est décalée | Corrigée | Oui (Core) |
| M4 | Mineure | Commande en cours non remise à zéro à la coupure | Corrigée | Non |
| C1 | Importante | Texte d'autorisation caméra inexact | Corrigée | Non |
| C2 | Moyenne | Partage de la caméra non journalisé | Corrigée | Oui (format, Core) |
| C3 | Moyenne | Démarrage de la caméra concurrent d'un arrêt | Corrigée | Non |

Les correctifs F1, F5, F6 et F7 viennent d'un audit antérieur (bilan du 27/11) dont le détail n'était pas disponible. Ils sont décrits en section 4. Les failles F2, F3, F4, F8 et F9 de ce même audit n'ont pas pu être retrouvées : voir la section 6.

## 3. Failles trouvées dans cette relecture

### A1. Un paquet authentique mais inattendu désynchronise le canal (importante)

- **Où :** `SecureChannel.decrypt` (`OpenEyeCore/.../Crypto/SecureChannel.swift`).
- **Problème :** le filtre « type attendu dans l'état courant » (`allowed`) était appliqué à l'étape 3, avant la vérification du compteur et du tag. Un paquet bien chiffré mais non attendu était refusé sans faire avancer `lastAccepted`, alors que l'émetteur avait déjà consommé son compteur. Tous les paquets suivants arrivaient avec `compteur + 2`, étaient refusés en `badCounter`, et la session se fermait au 20ᵉ rejet en 10 s.
- **Déclencheurs réels :** une preuve d'ancre (`journalAnchorProof`) arrivant après le délai de 10 s ; un `cmdResult` ou `cmdChallenge` arrivant après l'abandon de la commande côté iPhone. C'est la même classe de bug que celui de la commande caméra du 27/11, jamais corrigée en général.
- **Correction :** le décodage accepte tous les types chiffrés, puis le tag et le compteur sont vérifiés et le compteur est consommé, et seulement ensuite le type attendu est contrôlé (nouvelle étape 10 de `docs/protocole.md` §4.4). Un paquet inattendu reste refusé et compté comme un échec. Un paquet forgé (tag faux) n'avance toujours pas le compteur.
- **Tests :** `testUnexpectedTypeConsumesTheCounter`, `testForgedUnexpectedTypeDoesNotConsumeTheCounter`.

### A2. Keychain : suppression avant écriture (importante)

- **Où :** `Keychain.save` dans `ios/OpenEyeIOS/ParentKey.swift` et `macos/OpenEyeMac/Keychain.swift`.
- **Problème :** « supprimer puis ajouter ». Si l'ajout échoue, l'ancienne valeur est perdue. Sur l'iPhone, cela détruit l'ancre du journal : la session suivante repart sans ancre et une troncature du journal n'est plus détectable (la correction F5 signalait l'échec, mais l'ancre précédente était déjà supprimée). Sur le Mac, cela détruit la clé d'identité ou la clé du parent.
- **Correction :** `SecItemUpdate` d'abord, `SecItemAdd` si l'élément n'existe pas. Sur le Mac, la copie de l'autre trousseau n'est supprimée qu'après la réussite de l'écriture.
- **Test :** aucun (les apps n'ont pas de cible de test). À essayer à la main : appairer, relancer, vérifier que l'appairage et l'ancre survivent.

### A3. Le Mac recrée en silence sa clé d'identité (moyenne)

- **Où :** `MacSigner.loadOrCreate` (`macos/OpenEyeMac/MacIdentity.swift`).
- **Problème :** si la clé stockée était illisible, une nouvelle clé était générée et écrasait l'ancienne, sans rien dire. L'appairage devenait invalide sans explication et tout l'ancien journal était signalé « altéré ». Le repli de la Secure Enclave vers une clé logicielle était aussi silencieux.
- **Correction :** une identité illisible est mise de côté dans le Keychain (`mac-identity-illisible-<date>`) avant d'en créer une nouvelle. Si cette mise de côté échoue, l'app refuse de démarrer. Un message est affiché dans le statut du Mac, y compris pour le repli vers une clé logicielle.
- **Test :** aucun. À essayer à la main en corrompant l'entrée du Keychain.

### A4. Le journal n'est pas écrit avant d'agir (moyenne)

- **Où :** `JournalStore.append` et `MacSession`.
- **Problème :** `append` ne renvoyait rien et avalait les erreurs. Le Mac ouvrait la session, démarrait la capture et verrouillait l'écran même si l'écriture échouait. Si seul l'enregistrement sur disque échouait, la tête de journal annoncée au parent (Heartbeat) dépassait le fichier : après un redémarrage, l'iPhone pouvait afficher « journal altéré » à tort.
- **Correction :** nouveau `DurableJournal` dans le Core : une entrée n'existe que si son écriture a réussi, sinon la chaîne revient à l'état précédent. Le Mac refuse d'ouvrir la session (`sessionOpened`), arrête la capture déjà démarrée (`captureStarted`), refuse Verrouiller et Déverrouiller, et refuse l'appairage (`paired`) si l'entrée correspondante ne peut pas être écrite.
- **Tests :** `DurableJournalTests` (écriture avant retour, échec sans trace, reprise propre, `badData`, purge échouée).

### A5. Horodatage croissant exigé (moyenne)

- **Où :** étape 9 de `SecureChannel.decrypt`.
- **Problème :** `timestamp >= dernier horodatage reçu` repose sur l'horloge murale. Un léger recul (ajustement réseau de l'heure) faisait rejeter tous les paquets suivants jusqu'au rattrapage. Avec les nombreux fragments vidéo, 20 rejets en 10 s pouvaient fermer la session.
- **Correction :** l'ordre est déjà garanti par le compteur. Seul l'écart de 30 s avec l'horloge locale reste contrôlé (`docs/protocole.md` §4.4, étape 9).
- **Test :** `testClockStepBackwardsIsTolerated` (remplace `testTimestampCannotGoBackwards`).

## 3 bis. Constats sur le code caméra (relecture du 07/12, corrigés)

### C1. Le texte d'autorisation caméra de macOS est faux (importante)

- **Où :** `NSCameraUsageDescription` dans `macos/OpenEyeMac/Info.plist`.
- **Problème :** il annonce une caméra montrée « seulement quand il la demande (Face ID), pour une durée limitée ». Le code l'ouvre automatiquement à chaque visionnage, pendant toute sa durée (60 min au plus). La personne supervisée consent donc sur une description inexacte. Des commentaires de `ScreenStreamer.swift` (« activation signée », « désactivée par défaut ») sont périmés de la même façon.
- **Correction :** le texte macOS décrit désormais la caméra ouverte pendant tout le visionnage ; le texte Face ID de l'iPhone mentionne la caméra ; les commentaires périmés sont corrigés. **Reste à faire (A) :** l'analyse RGPD et la validation écrite de l'encadrant pour la caméra continue.
- **Test :** aucun (texte).

### C2. L'activation de la caméra n'est pas journalisée (moyenne)

- **Où :** `MacSession.startCamera`, `JournalEvent`.
- **Problème :** aucun événement du journal ne dit que la caméra a été partagée. Le journal ne permet pas de distinguer un visionnage avec caméra d'un visionnage écran seul (accès refusé).
- **Correction :** nouveaux événements `CAMERA_STARTED` (0x0B) et `CAMERA_STOPPED` (0x0C), décrits dans `docs/journal.md`. L'entrée est écrite avant que les images ne partent ; si elle échoue, la caméra n'est pas partagée. La mire de test n'est pas journalisée. Un journal contenant ces codes est illisible par une version antérieure de l'app Mac, qui le met de côté.
- **Test :** `CameraJournalTests` (format et vérification ; la règle d'écriture dans l'app n'est pas testée).

### C3. Démarrage de la caméra concurrent d'un arrêt (moyenne)

- **Où :** `MacSession.startCamera`, lancé dans une tâche séparée.
- **Problème :** `startCamera` ne vérifie pas que le visionnage qui l'a lancé est toujours en cours. S'il reprend pendant `end()` (après l'attente de l'autorisation ou de l'ouverture), alors que `streamer` n'est pas encore à `nil`, il peut brancher la caméra sur un flux en cours d'arrêt et laisser `cameraActive` à `true` : au visionnage suivant, la caméra ne démarre plus. S'il reprend pendant un **nouveau** visionnage et n'a pas obtenu de caméra, son `stopCamera()` coupe celle du nouveau.
- **Correction :** `startCamera(for:)` reçoit le flux du visionnage et vérifie après chaque attente qu'il est toujours en cours ; sinon il ne touche à rien. La caméra n'est plus ouverte si le visionnage s'est arrêté pendant la demande d'accès.
- **Test :** aucun. Constat déduit de la lecture de l'ordonnancement, non reproduit : à essayer en arrêtant le partage pendant la demande d'accès caméra, puis en rouvrant un visionnage.

## 4. Failles mineures

- **M1, déni de service sur la connexion unique du Mac.** Un appareil à portée pouvait occuper l'unique connexion ou brûler le QR avec un HMAC faux, et chaque paquet invalide lançait une tâche d'attente de 300 ms. Correction : un seul `Reject` par connexion, une seule coupure programmée à la fois, coupure de la connexion au 3ᵉ paquet invalide (`Limits.maxPreSessionRejects`), sans toucher au QR en cours. Le fait qu'une demande d'appairage invalide brûle le QR reste voulu (`Pairing.swift`).
- **M2, invitation du premier appareil trouvé.** `PhoneLink` n'invite plus que les appareils dont le nom commence par `OpenEye-`. Ce n'est pas une barrière de sécurité : un faux Mac ne voit rien (le handshake le refuse), mais ne monopolise plus la recherche par hasard.
- **M3, horloge de l'iPhone.** Un QR dont l'expiration est trop lointaine (iPhone en retard de plus de 30 s) lève `PairingError.clockSkew`, au lieu de « QR invalide ». L'iPhone demande de régler l'heure ; le message « QR expiré » suggère aussi de la vérifier. Test : `PairingTests` (cas `now: wall - 31`).
- **M4, commande en cours à la coupure.** Une coupure de liaison pendant la session remet à zéro la commande en cours et l'attente d'ancre : les boutons ne restent plus bloqués.

## 5. Correctifs de l'audit antérieur (bilan du 27/11)

| Réf. | Correction |
|---|---|
| F6 | `MacSession.confirmPairing` enregistre la clé du parent **avant** d'envoyer `PairAccept`. Si le Keychain refuse, le parent reçoit un refus. |
| F5 | L'échec d'écriture de l'ancre du journal (`AnchorStore.save`) est signalé au parent et l'ancre cesse d'être remplacée. |
| F7 | Les `baseAddress!` forcés de `VideoRenderer` et `ScreenStreamer` sont remplacés par un `guard` qui renvoie une erreur. |
| F1 | Le texte du QR copié (debug) est marqué confidentiel (`org.nspasteboard.ConcealedType`) et effacé après 60 s si le presse-papiers n'a pas changé. |

**Limite de F1 :** l'énoncé demandait un secret « limité à ce Mac ». Aucune API macOS fiable n'a été trouvée pour interdire le Presse-papiers universel : le marquage confidentiel ne vaut que pour les gestionnaires de presse-papiers qui le respectent.

## 6. Ce qui n'est pas couvert

- **F2, F3, F4, F8 et F9** de l'audit du 27/11 : leur description n'était pas disponible (ni dans le dépôt, ni dans l'historique, ni dans les sessions précédentes). Il est possible que certaines recoupent A1 à A5 ou les points mineurs, mais ce n'est pas vérifié. À rapprocher de l'audit d'origine.
- **A2 et A3** n'ont pas de test automatique : les apps n'ont pas de cible de test, et en ajouter une demande de modifier le projet Xcode.
- **Ce qui a été examiné et jugé correct :** nonces dérivés du compteur avec une clé par sens ; HKDF lié au transcript et aux identités ; signatures étiquetées par usage ; défi de commande à usage unique, borné dans le temps et lié à la session ; commitment de l'appairage ; bornes de taille avant allocation ; `FrameAssembler` borné ; chaînage, purge et ancre du journal ; filtrage de l'aperçu multitâche côté iPhone.
- **Limites déjà assumées ailleurs, non rouvertes :** troncature du journal après la dernière connexion, app Mac modifiée, administrateur qui tue l'app (L9), purge anticipée par avance de l'horloge du Mac.

## 7. Avant fusion

1. Lancer ⌘U et compiler les deux apps : les tests existants (131 au 27/11) doivent rester verts, avec les nouveaux.
2. Rejouer sur simulateur : caméra en vignette, arrêt pendant la demande d'accès caméra (C3), appairage, visionnage, Verrouiller/Déverrouiller, coupure de liaison pendant une commande, relance de l'app Mac et de l'app iPhone (A2, A3).
3. Faire relire par A les changements du canal chiffré (A1, A5) et de `docs/protocole.md` §4.4, qui est la partie la plus sensible.
