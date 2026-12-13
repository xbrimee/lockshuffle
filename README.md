# lockshuffle

[![Tests](https://github.com/xbrimee/lockshuffle/actions/workflows/tests.yml/badge.svg)](https://github.com/xbrimee/lockshuffle/actions/workflows/tests.yml)

Un nouveau fond d'écran chaque jour sur Windows, pour le bureau et l'écran de verrouillage. Les images viennent de vos photos ou de l'image du jour de Bing, de Wikimedia Commons ou de la NASA.

Il s'installe en un double-clic, sans droits administrateur et sans programme qui tourne en permanence.

## Pourquoi

Windows sait déjà changer le fond d'écran, mais il le fait mal :
- Le **diaporama** du bureau repasse souvent les mêmes images.
- **Windows Spotlight** n'affiche que les images choisies par Microsoft, avec des pastilles publicitaires par-dessus.
- L'**écran de verrouillage** ne peut pas suivre le même rythme que le bureau.
- Sur un PC d'école ou d'entreprise, ces réglages sont souvent bloqués.

lockshuffle règle ces quatre problèmes.

## Ce qu'il fait

- **Une image par jour**, à l'heure choisie. Si le PC était éteint, le changement se fait au démarrage.
- **Quatre sources d'images** :

  | Source | Ce que vous obtenez |
  |---|---|
  | Vos images | Un dossier de votre PC, dans un ordre aléatoire. Toutes les images passent avant qu'une revienne, et jamais deux fois de suite. |
  | Bing | La photo du jour de la page d'accueil de Bing, en 4K. |
  | Wikimedia Commons | La photo du jour de Wikimedia, sous licence libre. |
  | NASA | L'*Astronomy Picture of the Day*. |

- **Bureau, écran de verrouillage, ou les deux.**
- **Toujours net** : l'écran de verrouillage reçoit une copie recadrée à la taille exacte de l'écran. Elle est nette et se charge vite au déverrouillage. Une petite image n'est jamais agrandie.
- **Si une source ne répond pas**, comme le jour où l'image de la NASA est une vidéo ou que le serveur est en panne, on garde l'image actuelle, ou on en prend une de vos photos si vous avez donné un dossier.
- **L'image du jour revient à l'ouverture de session**, si un autre programme a changé le fond d'écran.
- **Rien n'est envoyé nulle part.** lockshuffle ne fait que télécharger l'image du jour de la source choisie.

## Installation

Il faut Windows 10 ou 11. Windows PowerShell 5.1 est déjà installé.

1. Téléchargez le projet avec **Code › Download ZIP**, puis décompressez-le.
2. Double-cliquez sur **`installer.cmd`** et répondez aux questions :

```
D'où viennent les images ?
  1. Mes images, dans un dossier de ce PC (ordre aléatoire, sans répétition)
  2. Bing : la photo du jour de la page d'accueil, en 4K
  3. Wikimedia Commons : la photo du jour, sous licence libre
  4. NASA : la photo d'astronomie du jour
Votre choix [1]: 2

Où mettre l'image ?
  1. Bureau et écran de verrouillage
  ...
```

La première image s'affiche tout de suite. Vous pouvez ensuite supprimer le dossier téléchargé : lockshuffle s'est copié dans `%LOCALAPPDATA%\lockshuffle`.

Si Windows affiche « Windows a protégé votre ordinateur », cliquez sur **Informations complémentaires**, puis **Exécuter quand même**. Le message apparaît pour tout script téléchargé.

### En ligne de commande

```powershell
# La photo Bing du jour, sur le bureau et l'écran de verrouillage, à 8 h
.\installer.ps1 -Source bing

# Vos photos, sur l'écran de verrouillage seulement, à 7 h 30
.\installer.ps1 -Source dossier -Dossier "$env:USERPROFILE\Pictures\Fonds" -Cible verrouillage -Heure 07:30

# La photo Wikimedia du jour, avec une copie gardée dans Images\lockshuffle
.\installer.ps1 -Source wikimedia -Archive
```

| Paramètre | Valeurs | Par défaut |
|---|---|---|
| `-Source` | `dossier`, `bing`, `wikimedia`, `nasa` | questions posées |
| `-Dossier` | dossier d'images, et dossier de secours pour les sources en ligne | |
| `-Cible` | `tout`, `bureau`, `verrouillage` | `tout` |
| `-Heure` | `HH:MM` | `08:00` |
| `-Ajustement` | `remplir`, `ajuster`, `etirer`, `centrer`, `etendre`, `mosaique` | `remplir` |
| `-Archive` | garde chaque image du jour dans `Images\lockshuffle` | non |
| `-CleNasa` | votre clé gratuite sur [api.nasa.gov](https://api.nasa.gov) | `DEMO_KEY` |

Relancez l'installeur pour changer de réglages.

## Utilisation

Avec un dossier d'images, le menu Démarrer contient le raccourci **« lockshuffle - image suivante »** pour passer à l'image suivante. Ajoutez ou retirez des images quand vous voulez : les nouvelles entrent au tour suivant.

Chaque changement est noté dans `%LOCALAPPDATA%\lockshuffle\journal.log`, avec le titre et le crédit de l'image :

```
2026-12-13 08:00  Petit mais robuste - Chevaux islandais au coucher de soleil (© Jude Limage/Getty Images) [bing]
```

## Désinstallation

Double-cliquez sur **`desinstaller.cmd`**. Cela supprime la tâche planifiée, le raccourci et le dossier `%LOCALAPPDATA%\lockshuffle`. Vos images ne sont jamais touchées.

## Comment ça marche

```
Tâche planifiée « lockshuffle » (chaque jour, et 1 min après l'ouverture de session)
  └─ lancer.vbs              lance PowerShell sans fenêtre
      └─ rotation.ps1        lit la config et l'état, choisit l'image, l'applique
          └─ Lockshuffle.psm1
              ├─ Select-ImageDuJour      une image par jour, tirage « sac mélangé »
              ├─ Get-ImageBing / Get-ImageWikimedia / Get-ImageNasa
              ├─ Save-ImageDuJour        téléchargement unique, 14 jours gardés
              ├─ Set-FondBureau          SystemParametersInfo (user32.dll)
              ├─ Convert-ImageEcran      recadrage à la taille de l'écran, avec cache
              └─ Set-EcranVerrouillage   API WinRT LockScreen
```

- **Le tirage** suit le principe du *shuffle bag* : on mélange toute la liste, on la vide une image à la fois, puis on la remélange. Si le nouveau tour commence par l'image qu'on vient de voir, elle est échangée avec la suivante.
- **Le bureau** est changé avec `SystemParametersInfo`, l'appel Windows qu'utilisent les Paramètres, avec le style d'affichage écrit dans le registre du compte.
- **L'écran de verrouillage** passe par l'API `Windows.System.UserProfile.LockScreen`, qui ne demande pas de droits administrateur. Windows PowerShell 5.1 ne sait pas attendre une opération WinRT : on la convertit en `Task` .NET avec `AsTask`, que l'on retrouve par réflexion.
- **Wikimedia** : l'original peut peser plus de 80 Mo. On demande à Commons une version de 3 840 px de large.

## Tests

32 tests [Pester 5](https://pester.dev) couvrent :
- le tirage : tour complet, aucune répétition sur 500 jours, image supprimée, image forcée, une image par jour ;
- la lecture des réponses de Bing, Wikimedia et de la NASA, avec des appels réseau simulés ;
- les styles de fond, le recadrage et le redimensionnement ;
- le cache des téléchargements.

```powershell
Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -SkipPublisherCheck
Invoke-Pester .\tests
```

Ils tournent sur GitHub Actions à chaque push, sous Windows PowerShell 5.1 et PowerShell 7.

## Crédits et licence

Les images de Bing et de la NASA appartiennent à leurs auteurs. Elles sont utilisées ici comme fond d'écran personnel, et leur crédit est noté dans le journal. Les images de Wikimedia Commons sont sous licence libre, et leur auteur et leur licence sont aussi notés dans le journal.

Code sous licence MIT.
