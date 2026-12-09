# Fiche matériel (J1, tâche 01)

Statut : **brouillon B** · Date : 2026-11-23, mis à jour le 2026-12-08 · Aucun numéro de série ni identifiant d'appareil

| Élément | Valeur | Source |
|---|---|---|
| Mac | Puce Apple M5 | PR #4 |
| macOS | 27.2.1 | PR #4 |
| Xcode | 27.2 | PR #4 |
| iPhone | iPhone 13, Face ID et Secure Enclave. **Non utilisable avec les Mac de l'école** (voir ci-dessous) | Relevé par B |
| iOS | 27.2.1 | Relevé par B |
| CI | Xcode 27.2, Swift 6.4.2, macOS 27.0.1 | Première exécution du 2026-11-23, PR #5 (app Mac rouge, correctif dans la PR #4) |
| Compte Apple en Personal Team | **Impossible** : les Mac de l'école bloquent tout compte Apple personnel | Constaté par B, 2026-12-08 |
| App installée sur l'iPhone (tâche 09) | **Non réalisée et abandonnée** : sans compte, pas de signature | Constaté par B, 2026-12-08 |
| Cible des essais et de la démo | **Simulateur iPhone de Xcode** ([essais-simulateur.md](essais-simulateur.md)) | Décision B, 2026-12-08 |

## Limites de la démonstration

Un Mac différent est attribué à chaque cours, sans compte Apple personnel ni droits administrateur. Ces contraintes sont **définitives**.

| Prévu au sujet | Dans la démonstration | Ce qui n'est donc **pas démontré** |
|---|---|---|
| Face ID sur l'iPhone | Face ID simulé (commande envoyée au simulateur) | La reconnaissance du visage et son refus réel |
| Clé du parent dans la Secure Enclave de l'iPhone | Clé logicielle de repli, propre au simulateur | La non-exportabilité de la clé et son invalidation si un visage est ajouté |
| Capture de l'écran du Mac | Mire de test, **Debug uniquement** | La capture réelle et son autorisation macOS |
| Scan du QR par la caméra | Texte du QR copié puis collé (**Debug uniquement**) | La lecture optique du QR |
| Installation sur l'iPhone 13 | Simulateur | La liaison entre deux appareils physiques (Bluetooth, Wi-Fi direct) |

Le code destiné au vrai matériel (Secure Enclave, Face ID, scanner de QR) est écrit mais **n'a jamais été exécuté sur un iPhone réel**.

La démonstration se fait avec un build **Debug**. En Release, il n'y a ni mire ni bouton de copie du QR, et rien n'est partagé sans autorisation de capture.

**À faire (A) :** transmettre ce tableau à l'enseignant et obtenir son accord écrit avant la soutenance.

## Contrainte : session Invité (Guest)

Aucun compte macOS permanent n'est possible. Le dossier de la session est effacé à la déconnexion.

| Effacé à chaque déconnexion | Conséquence |
|---|---|
| Code non poussé | Tout pousser avant de partir |
| Code récupéré et réglages Xcode | À refaire à chaque séance, sur un Mac différent |
| Clé du Mac, clé publique du parent | L'iPhone refuse le Mac (S2) : réappairage |
| Journal des visionnages | Ne vaut preuve que pendant une séance |

**Capture d'écran (prototype 14) :** l'autorisation demande un administrateur, que nous n'avons pas. La mire de test la remplace en Debug.

**Démo :** préparer le Mac le jour même et ne plus se déconnecter avant la fin.
