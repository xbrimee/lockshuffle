# lockshuffle - fonctions du module.
# Fichier en ASCII volontairement : Windows PowerShell 5.1 lit l'UTF-8 sans BOM comme de l'ANSI.

Set-StrictMode -Version 2

$script:Extensions = @('.jpg', '.jpeg', '.png')

function Get-ImagesDossier {
  <#
    .SYNOPSIS
    Liste les images (jpg, jpeg, png) d'un dossier, par nom de fichier.
  #>
  [CmdletBinding()]
  param([Parameter(Mandatory)][string]$Dossier)

  if (-not (Test-Path -LiteralPath $Dossier -PathType Container)) { return }
  $noms = @(Get-ChildItem -LiteralPath $Dossier -File -ErrorAction SilentlyContinue |
    Where-Object { $script:Extensions -contains $_.Extension.ToLowerInvariant() } |
    Sort-Object Name |
    ForEach-Object Name)
  return $noms   # a appeler avec @(...) pour toujours avoir un tableau
}

function Get-ProchaineImage {
  <#
    .SYNOPSIS
    Choisit la prochaine image facon "sac melange" (shuffle bag).

    .DESCRIPTION
    Toutes les images passent une fois, dans un ordre aleatoire, avant qu'une seule revienne.
    Quand le sac est vide, on le remplit a nouveau, en evitant que la premiere image du
    nouveau tour soit celle qu'on vient d'afficher. Les images supprimees du dossier sont
    retirees du sac ; les nouvelles entrent au tour suivant.

    .OUTPUTS
    [pscustomobject] avec Choix (l'image a afficher) et Reste (le sac pour les prochains jours).
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Images,
    [AllowEmptyCollection()][string[]]$Sac = @(),
    [string]$Derniere = '',
    [string]$Forcee = ''
  )

  if ($Images.Count -eq 0) { return $null }

  if ($Forcee) {
    $reste = @($Sac | Where-Object { $_ -and $_ -ne $Forcee -and ($Images -contains $_) })
    return [pscustomobject]@{ Choix = $Forcee; Reste = $reste }
  }

  $sacValide = @($Sac | Where-Object { $_ -and ($Images -contains $_) })
  if ($sacValide.Count -eq 0) {
    $sacValide = @($Images | Get-Random -Count $Images.Count)
    if ($sacValide.Count -gt 1 -and $sacValide[0] -eq $Derniere) {
      $tmp = $sacValide[0]; $sacValide[0] = $sacValide[1]; $sacValide[1] = $tmp
    }
  }

  $reste = @(if ($sacValide.Count -gt 1) { $sacValide[1..($sacValide.Count - 1)] })
  return [pscustomobject]@{ Choix = $sacValide[0]; Reste = $reste }
}

function Get-TailleRecadrage {
  <#
    .SYNOPSIS
    Calcule la zone de l'image source a garder pour remplir l'ecran sans deformer (recadrage centre).

    .OUTPUTS
    [pscustomobject] X, Y, Largeur, Hauteur dans l'image source.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][int]$SourceLargeur,
    [Parameter(Mandatory)][int]$SourceHauteur,
    [Parameter(Mandatory)][int]$EcranLargeur,
    [Parameter(Mandatory)][int]$EcranHauteur
  )

  $ratio = [Math]::Max($EcranLargeur / $SourceLargeur, $EcranHauteur / $SourceHauteur)
  $l = $EcranLargeur / $ratio
  $h = $EcranHauteur / $ratio
  return [pscustomobject]@{
    X       = [Math]::Round(($SourceLargeur - $l) / 2, 3)
    Y       = [Math]::Round(($SourceHauteur - $h) / 2, 3)
    Largeur = [Math]::Round($l, 3)
    Hauteur = [Math]::Round($h, 3)
  }
}

function Get-ResolutionEcran {
  <#
    .SYNOPSIS
    Resolution reelle de l'ecran principal (pas celle mise a l'echelle par Windows).
  #>
  [CmdletBinding()]
  param()

  try {
    $carte = Get-CimInstance Win32_VideoController -ErrorAction Stop |
      Where-Object CurrentHorizontalResolution | Select-Object -First 1
    if ($carte) {
      return [pscustomobject]@{ Largeur = [int]$carte.CurrentHorizontalResolution; Hauteur = [int]$carte.CurrentVerticalResolution }
    }
  } catch {}
  return [pscustomobject]@{ Largeur = 1920; Hauteur = 1080 }
}

function Convert-ImageEcran {
  <#
    .SYNOPSIS
    Cree une copie de l'image a la taille exacte de l'ecran, recadree au centre.

    .DESCRIPTION
    Une photo 4K pese lourd au deverrouillage, surtout quand la RAM est pleine. La copie
    a la taille de l'ecran reste nette et se charge beaucoup plus vite. Les copies sont
    gardees en cache et refaites seulement si l'original a change.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][string]$Source,
    [Parameter(Mandatory)][string]$Cache,
    [Parameter(Mandatory)][int]$Largeur,
    [Parameter(Mandatory)][int]$Hauteur
  )

  Add-Type -AssemblyName System.Drawing
  New-Item -ItemType Directory -Path $Cache -Force | Out-Null
  $nom = '{0}-{1}x{2}.jpg' -f [IO.Path]::GetFileNameWithoutExtension($Source), $Largeur, $Hauteur
  $cible = Join-Path $Cache $nom

  if ((Test-Path -LiteralPath $cible) -and (Get-Item -LiteralPath $cible).LastWriteTime -ge (Get-Item -LiteralPath $Source).LastWriteTime) {
    return $cible
  }

  $image = [Drawing.Image]::FromFile($Source)
  try {
    if ($image.Width -le $Largeur) {
      # Deja assez petite : on la garde telle quelle plutot que de l'agrandir (et la rendre floue).
      Copy-Item -LiteralPath $Source -Destination $cible -Force
      return $cible
    }

    $zone = Get-TailleRecadrage -SourceLargeur $image.Width -SourceHauteur $image.Height -EcranLargeur $Largeur -EcranHauteur $Hauteur
    $sortie = New-Object Drawing.Bitmap $Largeur, $Hauteur
    $g = [Drawing.Graphics]::FromImage($sortie)
    try {
      $g.InterpolationMode = 'HighQualityBicubic'
      $g.PixelOffsetMode = 'HighQuality'
      $g.SmoothingMode = 'HighQuality'
      $bords = New-Object Drawing.Imaging.ImageAttributes
      $bords.SetWrapMode('TileFlipXY')   # evite le liseret gris sur les bords
      $g.DrawImage($image, (New-Object Drawing.Rectangle 0, 0, $Largeur, $Hauteur),
        [single]$zone.X, [single]$zone.Y, [single]$zone.Largeur, [single]$zone.Hauteur, 'Pixel', $bords)
    } finally { $g.Dispose() }

    $jpeg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object MimeType -eq 'image/jpeg'
    $params = New-Object Drawing.Imaging.EncoderParameters 1
    $params.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), 95L
    $sortie.Save($cible, $jpeg, $params)
    $sortie.Dispose()
  } finally { $image.Dispose() }

  return $cible
}

function Set-EcranVerrouillage {
  <#
    .SYNOPSIS
    Applique une image a l'ecran de verrouillage du compte courant, sans droits administrateur.

    .DESCRIPTION
    Passe par l'API WinRT Windows.System.UserProfile.LockScreen. Windows PowerShell 5.1
    ne sait pas attendre les operations WinRT directement : on les convertit en Task .NET
    avec AsTask, retrouve par reflexion.
  #>
  [CmdletBinding()]
  param([Parameter(Mandatory)][string]$Chemin)

  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
  $null = [Windows.System.UserProfile.LockScreen, Windows.System.UserProfile, ContentType = WindowsRuntime]

  $methodes = [System.WindowsRuntimeSystemExtensions].GetMethods()
  $asTaskOp = $methodes | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'
  } | Select-Object -First 1
  $asTaskAction = $methodes | Where-Object {
    $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction'
  } | Select-Object -First 1

  $tache = $asTaskOp.MakeGenericMethod([Windows.Storage.StorageFile]).Invoke($null, @([Windows.Storage.StorageFile]::GetFileFromPathAsync($Chemin)))
  $null = $tache.Wait(-1)
  $null = $asTaskAction.Invoke($null, @([Windows.System.UserProfile.LockScreen]::SetImageFileAsync($tache.Result))).Wait(-1)
}

Export-ModuleMember -Function Get-ImagesDossier, Get-ProchaineImage, Get-TailleRecadrage, Get-ResolutionEcran, Convert-ImageEcran, Set-EcranVerrouillage
