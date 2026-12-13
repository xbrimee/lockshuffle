# lockshuffle

[![Tests](https://github.com/xbrimee/lockshuffle/actions/workflows/tests.yml/badge.svg)](https://github.com/xbrimee/lockshuffle/actions/workflows/tests.yml)

Une nouvelle image sur l'écran de verrouillage de Windows chaque jour, choisie dans votre propre dossier. Les images passent toutes avant qu'une revienne, et jamais deux fois de suite.

## Le problème

Windows ne fait tourner l'écran de verrouillage qu'avec les images Spotlight de Microsoft, ou avec un diaporama qui reprend souvent la même image et qui affiche les grandes photos floues ou en retard. Sur un PC géré par une école ou une entreprise, on n'a en général pas les droits administrateur pour aller plus loin.

En plus, une photo 4K en écran de verrouillage ralentit le déverrouillage quand la mémoire est presque pleine : l'empreinte est reconnue, mais la session met plusieurs secondes à s'ouvrir.

## Ce que fait lockshuffle

- **Une image par jour**, à l'heure choisie. Si le PC était éteint, le changement se fait au prochain démarrage.
- **Un vrai tirage au sort** : toutes les images passent une fois dans un ordre aléatoire, puis un nouveau tour commence. Jamais deux fois la même d'affilée, même d'un tour à l'autre.
- **Net et léger** : chaque image est recadrée au centre et ramenée à la taille exacte de l'écran. Elle reste nette et se charge vite au déverrouillage. Une image plus petite que l'écran n'est jamais agrandie.
- **Sans droits administrateur** : tout se passe dans le compte de l'utilisateur.
- **Rien de lourd** : pas de programme qui tourne en fond, juste une tâche planifiée de quelques secondes par jour.

## Installation

Il faut Windows 10 ou 11, avec Windows PowerShell 5.1 (déjà installé sur Windows).

1. Mettez vos images (`.jpg`, `.jpeg` ou `.png`) dans un dossier, par exemple `Images\Verrouillage`. L'idéal, ce sont des images au moins aussi grandes que votre écran.
2. Téléchargez le dépôt, puis lancez dans PowerShell, depuis son dossier :

```powershell
powershell -ExecutionPolicy Bypass -File .\installer.ps1 -Dossier "$env:USERPROFILE\Pictures\Verrouillage"
```

L'image change tout de suite, puis tous les jours à midi. Pour une autre heure :

```powershell
powershell -ExecutionPolicy Bypass -File .\installer.ps1 -Dossier "D:\Fonds" -Heure "07:30"
```

Les scripts sont copiés dans `%LOCALAPPDATA%\lockshuffle`. Vous pouvez ensuite supprimer le dossier téléchargé.

## Utilisation

Ajoutez ou supprimez des images dans le dossier quand vous voulez. Les nouvelles entrent au tour suivant, et celles supprimées sont retirées du tirage.

Pour changer d'image tout de suite, ou en choisir une précise :

```powershell
& "$env:LOCALAPPDATA\lockshuffle\app\rotation.ps1"
& "$env:LOCALAPPDATA\lockshuffle\app\rotation.ps1" -Image "plage.jpg"
```

Chaque changement est noté dans `%LOCALAPPDATA%\lockshuffle\journal.log`.

## Désinstallation

```powershell
powershell -ExecutionPolicy Bypass -File .\desinstaller.ps1
```

Cela supprime la tâche planifiée et le dossier `%LOCALAPPDATA%\lockshuffle`. Vos images ne sont jamais touchées.

## Comment ça marche

```
Tâche planifiée (tous les jours)
  └─ lancer.vbs           lance PowerShell sans fenêtre
      └─ rotation.ps1     lit la config et l'état, puis appelle le module
          └─ Lockshuffle.psm1
              ├─ Get-ProchaineImage     tirage « sac mélangé »
              ├─ Convert-ImageEcran     recadrage et redimensionnement à la taille de l'écran (avec cache)
              └─ Set-EcranVerrouillage  applique l'image via l'API Windows
```

- **Le tirage** suit le principe du *shuffle bag* : on mélange toute la liste, on la vide une image à la fois, puis on la remélange. Si le nouveau tour commence par l'image qu'on vient de voir, elle est échangée avec la suivante. Le sac restant est gardé dans `etat.json` d'un jour à l'autre.
- **L'image est appliquée** avec l'API `Windows.System.UserProfile.LockScreen`, la même que celle des applications du Store, qui ne demande pas de droits administrateur. Windows PowerShell ne sait pas attendre directement une opération WinRT : on la convertit en `Task` .NET avec `AsTask`, que l'on retrouve par réflexion.
- **Le redimensionnement** utilise `System.Drawing` en bicubique haute qualité, avec un JPEG de qualité 95. Les copies sont gardées en cache et refaites seulement si l'original change.

## Tests

Les tests utilisent [Pester 5](https://pester.dev). Ils couvrent le tirage (tour complet, pas de répétition sur 500 jours, image supprimée, image forcée), le calcul du recadrage et le redimensionnement.

```powershell
Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -SkipPublisherCheck
Invoke-Pester .\tests
```

Ils tournent aussi sur GitHub Actions à chaque push, sous Windows PowerShell 5.1 et PowerShell 7.

## Licence

MIT
