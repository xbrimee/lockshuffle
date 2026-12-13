# lockshuffle - fonctions du module.
# Fichiers enregistrés en UTF-8 avec BOM : sans BOM, Windows PowerShell 5.1 lirait les accents de travers.

Set-StrictMode -Version 2

$script:Extensions = @('.jpg', '.jpeg', '.png')
$script:AgentWeb = 'lockshuffle/1.0 (+https://github.com/xbrimee/lockshuffle)'
$script:Styles = @{
  remplir  = @{ WallpaperStyle = 10; TileWallpaper = 0 }
  ajuster  = @{ WallpaperStyle = 6; TileWallpaper = 0 }
  etirer   = @{ WallpaperStyle = 2; TileWallpaper = 0 }
  centrer  = @{ WallpaperStyle = 0; TileWallpaper = 0 }
  etendre  = @{ WallpaperStyle = 22; TileWallpaper = 0 }
  mosaique = @{ WallpaperStyle = 0; TileWallpaper = 1 }
}

# --- Outils internes ---------------------------------------------------------------

function Get-Valeur {
  # Lit une propriété qui peut manquer (les réponses des API ne sont pas toujours complètes).
  param($Objet, [string]$Nom)
  if ($null -ne $Objet -and $Objet.PSObject.Properties[$Nom]) { return $Objet.$Nom }
  return $null
}

function Initialize-Reseau {
  # Windows PowerShell 5.1 n'active pas toujours TLS 1.2, exigé par les trois sources.
  [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

function Get-ExtensionMime {
  param([string]$Mime)
  switch ($Mime) {
    'image/jpeg' { return '.jpg' }
    'image/png' { return '.png' }
    default { return $null }
  }
}

# --- Images d'un dossier -----------------------------------------------------------

function Get-ImagesDossier {
  <#
    .SYNOPSIS
    Liste les images (jpg, jpeg, png) d'un dossier, par nom de fichier.
    À appeler avec @(...) pour toujours obtenir un tableau.
  #>
  [CmdletBinding()]
  param([Parameter(Mandatory)][string]$Dossier)

  if (-not (Test-Path -LiteralPath $Dossier -PathType Container)) { return }
  Get-ChildItem -LiteralPath $Dossier -File -ErrorAction SilentlyContinue |
    Where-Object { $script:Extensions -contains $_.Extension.ToLowerInvariant() } |
    Sort-Object Name |
    ForEach-Object Name
}

function Get-ProchaineImage {
  <#
    .SYNOPSIS
    Choisit la prochaine image façon « sac mélangé » (shuffle bag).

    .DESCRIPTION
    Toutes les images passent une fois, dans un ordre aléatoire, avant qu'une seule revienne.
    Quand le sac est vide, on le remplit à nouveau, en évitant que la première image du
    nouveau tour soit celle qu'on vient d'afficher. Les images supprimées du dossier sont
    retirées du sac ; les nouvelles entrent au tour suivant.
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

function Select-ImageDuJour {
  <#
    .SYNOPSIS
    Décide quelle image du dossier afficher aujourd'hui.

    .DESCRIPTION
    Une image par jour : si on a déjà tiré une image aujourd'hui, on la garde (la tâche se
    relance aussi à l'ouverture de session, pour remettre le fond si un autre programme l'a
    changé). -Suivante ou -Forcee passent outre et tirent une nouvelle image.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][AllowEmptyCollection()][string[]]$Images,
    [AllowEmptyCollection()][string[]]$Sac = @(),
    [string]$Derniere = '',
    [string]$DateDerniere = '',
    [Parameter(Mandatory)][string]$Aujourdhui,
    [switch]$Suivante,
    [string]$Forcee = ''
  )

  if ($Images.Count -eq 0) { return $null }

  if (-not $Suivante -and -not $Forcee -and $DateDerniere -eq $Aujourdhui -and $Derniere -and ($Images -contains $Derniere)) {
    return [pscustomobject]@{ Choix = $Derniere; Reste = @($Sac); Nouvelle = $false }
  }

  $tirage = Get-ProchaineImage -Images $Images -Sac $Sac -Derniere $Derniere -Forcee $Forcee
  return [pscustomobject]@{ Choix = $tirage.Choix; Reste = @($tirage.Reste); Nouvelle = $true }
}

# --- Images du jour en ligne -------------------------------------------------------

function Get-ImageBing {
  <#
    .SYNOPSIS
    Image du jour de la page d'accueil de Bing, en 4K (UHD).
  #>
  [CmdletBinding()]
  param([string]$Marche = 'fr-FR')

  Initialize-Reseau
  $reponse = Invoke-RestMethod -Uri "https://www.bing.com/HPImageArchive.aspx?format=js&idx=0&n=1&mkt=$Marche" `
    -UserAgent $script:AgentWeb -TimeoutSec 30
  $image = @(Get-Valeur $reponse 'images')[0]
  $base = Get-Valeur $image 'urlbase'
  if (-not $base) { throw 'Bing : pas d''image dans la réponse.' }

  return [pscustomobject]@{
    Source    = 'bing'
    Id        = 'bing-' + (Get-Valeur $image 'startdate')
    Url       = 'https://www.bing.com' + $base + '_UHD.jpg'
    Extension = '.jpg'
    Titre     = [string](Get-Valeur $image 'title')
    Credit    = [string](Get-Valeur $image 'copyright')
  }
}

function Get-ImageWikimedia {
  <#
    .SYNOPSIS
    Image du jour de Wikimedia Commons (photos sous licence libre), à la largeur demandée.

    .DESCRIPTION
    L'original peut peser plus de 80 Mo : on demande à Commons une version redimensionnée.
    Les jours où l'image du jour n'est pas une photo (SVG, TIFF, GIF), on lève une erreur.
  #>
  [CmdletBinding()]
  param(
    [datetime]$Date = (Get-Date),
    [int]$Largeur = 3840
  )

  Initialize-Reseau
  $jour = $Date.ToString('yyyy/MM/dd', [Globalization.CultureInfo]::InvariantCulture)
  $flux = Invoke-RestMethod -Uri "https://api.wikimedia.org/feed/v1/wikipedia/en/featured/$jour" `
    -UserAgent $script:AgentWeb -TimeoutSec 30
  $image = Get-Valeur $flux 'image'
  $fichier = Get-Valeur $image 'title'
  if (-not $fichier) { throw 'Wikimedia : pas d''image du jour.' }

  $requete = 'https://commons.wikimedia.org/w/api.php?action=query&format=json&prop=imageinfo' +
    "&iiprop=url%7Cmime&iiurlwidth=$Largeur&titles=" + [uri]::EscapeDataString($fichier)
  $details = Invoke-RestMethod -Uri $requete -UserAgent $script:AgentWeb -TimeoutSec 30
  $page = @((Get-Valeur (Get-Valeur $details 'query') 'pages').PSObject.Properties)[0].Value
  $info = @(Get-Valeur $page 'imageinfo')[0]

  $extension = Get-ExtensionMime (Get-Valeur $info 'mime')
  if (-not $extension) { throw ('Wikimedia : l''image du jour n''est pas une photo ({0}).' -f (Get-Valeur $info 'mime')) }
  $url = Get-Valeur $info 'thumburl'
  if (-not $url) { $url = Get-Valeur $info 'url' }

  $description = [string](Get-Valeur (Get-Valeur $image 'description') 'text')
  if ($description.Length -gt 140) { $description = $description.Substring(0, 137) + '...' }
  $auteur = [string](Get-Valeur (Get-Valeur $image 'artist') 'text')
  $licence = [string](Get-Valeur (Get-Valeur $image 'license') 'type')

  return [pscustomobject]@{
    Source    = 'wikimedia'
    Id        = 'wikimedia-' + $Date.ToString('yyyyMMdd')
    Url       = $url
    Extension = $extension
    Titre     = $description
    Credit    = (@($auteur, $licence) | Where-Object { $_ }) -join ', '
  }
}

function Get-ImageNasa {
  <#
    .SYNOPSIS
    Astronomy Picture of the Day de la NASA (APOD).

    .DESCRIPTION
    DEMO_KEY suffit pour une image par jour. Pour une clé personnelle gratuite : https://api.nasa.gov
    Certains jours, l'APOD est une vidéo : on lève alors une erreur.
  #>
  [CmdletBinding()]
  param([string]$Cle = 'DEMO_KEY')

  Initialize-Reseau
  $apod = Invoke-RestMethod -Uri "https://api.nasa.gov/planetary/apod?api_key=$Cle" -UserAgent $script:AgentWeb -TimeoutSec 30
  if ((Get-Valeur $apod 'media_type') -ne 'image') { throw 'NASA : l''image du jour est une vidéo aujourd''hui.' }

  $url = Get-Valeur $apod 'hdurl'
  if (-not $url) { $url = Get-Valeur $apod 'url' }
  $extension = [IO.Path]::GetExtension(([uri]$url).AbsolutePath).ToLowerInvariant()
  if ($script:Extensions -notcontains $extension) { throw "NASA : format non pris en charge ($extension)." }
  if ($extension -eq '.jpeg') { $extension = '.jpg' }

  $credit = Get-Valeur $apod 'copyright'
  if (-not $credit) { $credit = 'NASA' }

  return [pscustomobject]@{
    Source    = 'nasa'
    Id        = 'nasa-' + ([string](Get-Valeur $apod 'date') -replace '-', '')
    Url       = $url
    Extension = $extension
    Titre     = [string](Get-Valeur $apod 'title')
    Credit    = ([string]$credit).Trim()
  }
}

function Get-ImageEnLigne {
  <#
    .SYNOPSIS
    Infos de l'image du jour pour la source demandée : bing, wikimedia ou nasa.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][ValidateSet('bing', 'wikimedia', 'nasa')][string]$Source,
    [string]$Marche = 'fr-FR',
    [string]$CleNasa = 'DEMO_KEY'
  )

  switch ($Source) {
    'bing' { return Get-ImageBing -Marche $Marche }
    'wikimedia' { return Get-ImageWikimedia }
    'nasa' { return Get-ImageNasa -Cle $CleNasa }
  }
}

function Save-ImageDuJour {
  <#
    .SYNOPSIS
    Télécharge l'image du jour (une seule fois) et renvoie son chemin.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)]$Image,
    [Parameter(Mandatory)][string]$Dossier
  )

  New-Item -ItemType Directory -Path $Dossier -Force | Out-Null
  $chemin = Join-Path $Dossier ($Image.Id + $Image.Extension)
  if ((Test-Path -LiteralPath $chemin) -and (Get-Item -LiteralPath $chemin).Length -gt 0) { return $chemin }

  Initialize-Reseau
  $partiel = "$chemin.part"
  $progression = $ProgressPreference
  $ProgressPreference = 'SilentlyContinue'   # la barre de progression ralentit beaucoup PowerShell 5.1
  try {
    Invoke-WebRequest -Uri $Image.Url -OutFile $partiel -UserAgent $script:AgentWeb -UseBasicParsing -TimeoutSec 120
  } finally { $ProgressPreference = $progression }
  Move-Item -LiteralPath $partiel -Destination $chemin -Force
  return $chemin
}

function Remove-AnciennesImages {
  <#
    .SYNOPSIS
    Ne garde que les N dernières images téléchargées.
  #>
  [CmdletBinding(SupportsShouldProcess)]
  param(
    [Parameter(Mandatory)][string]$Dossier,
    [int]$Garder = 14
  )

  if (-not (Test-Path -LiteralPath $Dossier)) { return }
  Get-ChildItem -LiteralPath $Dossier -File |
    Sort-Object LastWriteTime -Descending |
    Select-Object -Skip $Garder |
    ForEach-Object { if ($PSCmdlet.ShouldProcess($_.FullName, 'Supprimer')) { Remove-Item -LiteralPath $_.FullName -Force } }
}

# --- Écran --------------------------------------------------------------------------

function Get-TailleRecadrage {
  <#
    .SYNOPSIS
    Zone de l'image source à garder pour remplir l'écran sans déformer (recadrage centré).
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
    Résolution réelle de l'écran principal (pas celle mise à l'échelle par Windows).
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
    Copie de l'image à la taille exacte de l'écran, recadrée au centre.

    .DESCRIPTION
    Une photo 4K pèse lourd au déverrouillage, surtout quand la mémoire est pleine. La copie
    à la taille de l'écran reste nette et se charge beaucoup plus vite. Les copies sont
    gardées en cache et refaites seulement si l'original a changé.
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
      # Déjà assez petite : on la garde telle quelle plutôt que de l'agrandir (et la rendre floue).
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
      $bords.SetWrapMode('TileFlipXY')   # évite un liseré gris sur les bords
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

function Get-StyleFond {
  <#
    .SYNOPSIS
    Valeurs de registre de Windows pour chaque façon d'afficher le fond d'écran.
  #>
  [CmdletBinding()]
  param([Parameter(Mandatory)][ValidateSet('remplir', 'ajuster', 'etirer', 'centrer', 'etendre', 'mosaique')][string]$Ajustement)

  $style = $script:Styles[$Ajustement.ToLowerInvariant()]
  return [pscustomobject]@{ WallpaperStyle = $style.WallpaperStyle; TileWallpaper = $style.TileWallpaper }
}

function Set-FondBureau {
  <#
    .SYNOPSIS
    Applique une image comme fond d'écran du bureau, pour le compte courant.
  #>
  [CmdletBinding()]
  param(
    [Parameter(Mandatory)][string]$Chemin,
    [string]$Ajustement = 'remplir'
  )

  $style = Get-StyleFond -Ajustement $Ajustement
  $cle = 'HKCU:\Control Panel\Desktop'
  Set-ItemProperty -Path $cle -Name WallpaperStyle -Value ([string]$style.WallpaperStyle)
  Set-ItemProperty -Path $cle -Name TileWallpaper -Value ([string]$style.TileWallpaper)

  if (-not ('Lockshuffle.Bureau' -as [type])) {
    Add-Type -Namespace Lockshuffle -Name Bureau -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern bool SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
'@
  }
  # SPI_SETDESKWALLPAPER = 0x14 ; SPIF_UPDATEINIFILE | SPIF_SENDCHANGE = 0x03
  if (-not [Lockshuffle.Bureau]::SystemParametersInfo(0x14, 0, $Chemin, 0x03)) {
    throw (New-Object ComponentModel.Win32Exception ([Runtime.InteropServices.Marshal]::GetLastWin32Error()))
  }
}

function Set-EcranVerrouillage {
  <#
    .SYNOPSIS
    Applique une image à l'écran de verrouillage du compte courant, sans droits administrateur.

    .DESCRIPTION
    Passe par l'API WinRT Windows.System.UserProfile.LockScreen. Windows PowerShell 5.1
    ne sait pas attendre les opérations WinRT directement : on les convertit en Task .NET
    avec AsTask, retrouvé par réflexion.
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

Export-ModuleMember -Function Get-ImagesDossier, Get-ProchaineImage, Select-ImageDuJour,
  Get-ImageBing, Get-ImageWikimedia, Get-ImageNasa, Get-ImageEnLigne, Save-ImageDuJour, Remove-AnciennesImages,
  Get-TailleRecadrage, Get-ResolutionEcran, Convert-ImageEcran, Get-StyleFond, Set-FondBureau, Set-EcranVerrouillage
