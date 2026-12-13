# Tests Pester 5 :  Invoke-Pester .\tests
# Les appels réseau sont simulés (Mock) : les tests ne dépendent pas de Bing, Wikimedia ou de la NASA.

BeforeAll {
  Import-Module (Join-Path $PSScriptRoot '..\src\Lockshuffle.psm1') -Force
}

Describe 'Get-ProchaineImage' {
  BeforeAll {
    $images = @('a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg')
  }

  It 'fait passer toutes les images une fois avant d''en répéter une' {
    $sac = @(); $derniere = ''; $vues = @()
    foreach ($i in 1..$images.Count) {
      $t = Get-ProchaineImage -Images $images -Sac $sac -Derniere $derniere
      $vues += $t.Choix; $sac = @($t.Reste); $derniere = $t.Choix
    }
    ($vues | Sort-Object) -join ',' | Should -Be (($images | Sort-Object) -join ',')
  }

  It 'n''affiche jamais deux fois la même image d''affilée, même entre deux tours' {
    $sac = @(); $derniere = ''
    foreach ($i in 1..500) {
      $t = Get-ProchaineImage -Images $images -Sac $sac -Derniere $derniere
      $t.Choix | Should -Not -Be $derniere
      $sac = @($t.Reste); $derniere = $t.Choix
    }
  }

  It 'retire du sac une image supprimée du dossier' {
    $t = Get-ProchaineImage -Images @('a.jpg', 'c.jpg') -Sac @('b.jpg', 'c.jpg', 'a.jpg')
    $t.Choix | Should -Be 'c.jpg'
    $t.Reste | Should -Be @('a.jpg')
  }

  It 'force une image et la retire du sac' {
    $t = Get-ProchaineImage -Images $images -Sac @('b.jpg', 'c.jpg') -Forcee 'c.jpg'
    $t.Choix | Should -Be 'c.jpg'
    $t.Reste | Should -Be @('b.jpg')
  }

  It 'fonctionne avec une seule image' {
    $t = Get-ProchaineImage -Images @('seule.png') -Derniere 'seule.png'
    $t.Choix | Should -Be 'seule.png'
    @($t.Reste).Count | Should -Be 0
  }

  It 'renvoie $null sans image' {
    Get-ProchaineImage -Images @() | Should -BeNullOrEmpty
  }
}

Describe 'Select-ImageDuJour' {
  BeforeAll {
    $images = @('a.jpg', 'b.jpg', 'c.jpg')
  }

  It 'garde la même image toute la journée' {
    $t = Select-ImageDuJour -Images $images -Sac @('c.jpg') -Derniere 'b.jpg' -DateDerniere '2026-12-13' -Aujourdhui '2026-12-13'
    $t.Choix | Should -Be 'b.jpg'
    $t.Nouvelle | Should -BeFalse
    $t.Reste | Should -Be @('c.jpg')
  }

  It 'tire une nouvelle image le lendemain' {
    $t = Select-ImageDuJour -Images $images -Sac @('c.jpg') -Derniere 'b.jpg' -DateDerniere '2026-12-13' -Aujourdhui '2026-12-14'
    $t.Choix | Should -Be 'c.jpg'
    $t.Nouvelle | Should -BeTrue
  }

  It 'passe à la suivante avec -Suivante, même le jour même' {
    $t = Select-ImageDuJour -Images $images -Sac @('c.jpg') -Derniere 'b.jpg' -DateDerniere '2026-12-13' -Aujourdhui '2026-12-13' -Suivante
    $t.Choix | Should -Be 'c.jpg'
  }

  It 'tire une nouvelle image si celle du jour a été supprimée du dossier' {
    $t = Select-ImageDuJour -Images @('a.jpg', 'c.jpg') -Sac @() -Derniere 'b.jpg' -DateDerniere '2026-12-13' -Aujourdhui '2026-12-13'
    $t.Choix | Should -BeIn @('a.jpg', 'c.jpg')
    $t.Nouvelle | Should -BeTrue
  }
}

Describe 'Get-ImageBing' {
  It 'construit l''adresse 4K et garde le titre et le crédit' {
    Mock Invoke-RestMethod -ModuleName Lockshuffle {
      [pscustomobject]@{ images = @([pscustomobject]@{
        startdate = '20261213'; urlbase = '/th?id=OHR.Exemple_FR-FR123'
        title = 'Petit mais robuste'; copyright = 'Chevaux islandais (© Photographe)'
      }) }
    }
    $i = Get-ImageBing -Marche 'fr-FR'
    $i.Url | Should -Be 'https://www.bing.com/th?id=OHR.Exemple_FR-FR123_UHD.jpg'
    $i.Id | Should -Be 'bing-20261213'
    $i.Extension | Should -Be '.jpg'
    $i.Titre | Should -Be 'Petit mais robuste'
    $i.Credit | Should -Match 'Photographe'
    Should -Invoke Invoke-RestMethod -ModuleName Lockshuffle -Times 1 -ParameterFilter { $Uri -like '*mkt=fr-FR*' }
  }

  It 'signale une réponse vide' {
    Mock Invoke-RestMethod -ModuleName Lockshuffle { [pscustomobject]@{ images = @() } }
    { Get-ImageBing } | Should -Throw '*Bing*'
  }
}

Describe 'Get-ImageWikimedia' {
  BeforeAll {
    $flux = [pscustomobject]@{ image = [pscustomobject]@{
      title       = 'File:Lagon.jpg'
      description = [pscustomobject]@{ text = 'Un lagon vu du ciel' }
      artist      = [pscustomobject]@{ text = 'Une photographe' }
      license     = [pscustomobject]@{ type = 'CC BY-SA 4.0' }
    } }
  }

  It 'demande une version redimensionnée plutôt que l''original' {
    Mock Invoke-RestMethod -ModuleName Lockshuffle -ParameterFilter { $Uri -like '*api.wikimedia.org*' } { $flux }
    Mock Invoke-RestMethod -ModuleName Lockshuffle -ParameterFilter { $Uri -like '*commons.wikimedia.org*' } {
      [pscustomobject]@{ query = [pscustomobject]@{ pages = [pscustomobject]@{ '42' = [pscustomobject]@{
        imageinfo = @([pscustomobject]@{ mime = 'image/jpeg'; url = 'https://upload/original.jpg'; thumburl = 'https://upload/3840px-Lagon.jpg' })
      } } } }
    }
    $i = Get-ImageWikimedia -Date ([datetime]'2026-12-13')
    $i.Url | Should -Be 'https://upload/3840px-Lagon.jpg'
    $i.Id | Should -Be 'wikimedia-20261213'
    $i.Credit | Should -Be 'Une photographe, CC BY-SA 4.0'
    Should -Invoke Invoke-RestMethod -ModuleName Lockshuffle -ParameterFilter { $Uri -like '*featured/2026/12/13' } -Times 1
    Should -Invoke Invoke-RestMethod -ModuleName Lockshuffle -ParameterFilter { $Uri -like '*iiurlwidth=3840*' } -Times 1
  }

  It 'refuse une image du jour qui n''est pas une photo' {
    Mock Invoke-RestMethod -ModuleName Lockshuffle -ParameterFilter { $Uri -like '*api.wikimedia.org*' } { $flux }
    Mock Invoke-RestMethod -ModuleName Lockshuffle -ParameterFilter { $Uri -like '*commons.wikimedia.org*' } {
      [pscustomobject]@{ query = [pscustomobject]@{ pages = [pscustomobject]@{ '42' = [pscustomobject]@{
        imageinfo = @([pscustomobject]@{ mime = 'image/svg+xml'; url = 'https://upload/carte.svg' })
      } } } }
    }
    { Get-ImageWikimedia -Date ([datetime]'2026-12-13') } | Should -Throw '*pas une photo*'
  }
}

Describe 'Get-ImageNasa' {
  It 'prend la version HD' {
    Mock Invoke-RestMethod -ModuleName Lockshuffle {
      [pscustomobject]@{ media_type = 'image'; date = '2026-12-13'; title = 'Nébuleuse'
        url = 'https://apod.nasa.gov/image/petite.jpg'; hdurl = 'https://apod.nasa.gov/image/grande.jpg'; copyright = "`nUn astronome " }
    }
    $i = Get-ImageNasa
    $i.Url | Should -Be 'https://apod.nasa.gov/image/grande.jpg'
    $i.Id | Should -Be 'nasa-20261213'
    $i.Credit | Should -Be 'Un astronome'
  }

  It 'refuse les jours de vidéo' {
    Mock Invoke-RestMethod -ModuleName Lockshuffle { [pscustomobject]@{ media_type = 'video'; date = '2026-12-13'; url = 'https://youtube.com/x' } }
    { Get-ImageNasa } | Should -Throw '*vidéo*'
  }
}

Describe 'Get-StyleFond' {
  It 'traduit <Ajustement> en WallpaperStyle <Style>' -TestCases @(
    @{ Ajustement = 'remplir'; Style = 10; Tile = 0 }
    @{ Ajustement = 'ajuster'; Style = 6; Tile = 0 }
    @{ Ajustement = 'etirer'; Style = 2; Tile = 0 }
    @{ Ajustement = 'centrer'; Style = 0; Tile = 0 }
    @{ Ajustement = 'etendre'; Style = 22; Tile = 0 }
    @{ Ajustement = 'mosaique'; Style = 0; Tile = 1 }
  ) {
    $s = Get-StyleFond -Ajustement $Ajustement
    $s.WallpaperStyle | Should -Be $Style
    $s.TileWallpaper | Should -Be $Tile
  }

  It 'refuse un ajustement inconnu' {
    { Get-StyleFond -Ajustement 'zoom' } | Should -Throw
  }
}

Describe 'Get-TailleRecadrage' {
  It 'coupe les côtés d''une image plus large que l''écran' {
    $z = Get-TailleRecadrage -SourceLargeur 4000 -SourceHauteur 2000 -EcranLargeur 1920 -EcranHauteur 1080
    $z.Hauteur | Should -Be 2000
    [Math]::Round($z.Largeur) | Should -Be 3556
    [Math]::Round($z.X) | Should -Be 222
    $z.Y | Should -Be 0
  }

  It 'coupe le haut et le bas d''une image en portrait' {
    $z = Get-TailleRecadrage -SourceLargeur 3000 -SourceHauteur 4000 -EcranLargeur 1920 -EcranHauteur 1080
    $z.Largeur | Should -Be 3000
    [Math]::Round($z.Hauteur) | Should -Be 1688
    $z.X | Should -Be 0
  }

  It 'garde toute l''image quand le format est déjà celui de l''écran' {
    $z = Get-TailleRecadrage -SourceLargeur 3840 -SourceHauteur 2160 -EcranLargeur 1920 -EcranHauteur 1080
    $z.X | Should -Be 0
    $z.Y | Should -Be 0
    $z.Largeur | Should -Be 3840
  }
}

Describe 'Fichiers' {
  It 'Get-ImagesDossier ne garde que les jpg, jpeg et png' {
    $d = Join-Path $TestDrive 'fonds'
    New-Item -ItemType Directory -Path $d | Out-Null
    'x' | Set-Content (Join-Path $d 'un.jpg')
    'x' | Set-Content (Join-Path $d 'deux.PNG')
    'x' | Set-Content (Join-Path $d 'notes.txt')
    @(Get-ImagesDossier -Dossier $d) | Should -Be @('deux.PNG', 'un.jpg')
  }

  It 'Get-ImagesDossier renvoie une liste vide si le dossier n''existe pas' {
    @(Get-ImagesDossier -Dossier (Join-Path $TestDrive 'absent')).Count | Should -Be 0
  }

  It 'Save-ImageDuJour ne retélécharge pas une image déjà présente' {
    Mock Invoke-WebRequest -ModuleName Lockshuffle { 'x' | Set-Content $OutFile }
    $image = [pscustomobject]@{ Id = 'bing-20261213'; Extension = '.jpg'; Url = 'https://exemple/image.jpg' }
    $dossier = Join-Path $TestDrive 'telechargements'
    $premier = Save-ImageDuJour -Image $image -Dossier $dossier
    $second = Save-ImageDuJour -Image $image -Dossier $dossier
    $second | Should -Be $premier
    Test-Path $premier | Should -BeTrue
    Should -Invoke Invoke-WebRequest -ModuleName Lockshuffle -Times 1 -Exactly
  }

  It 'Remove-AnciennesImages garde les plus récentes' {
    $d = Join-Path $TestDrive 'vieux'
    New-Item -ItemType Directory -Path $d | Out-Null
    foreach ($i in 1..5) {
      $f = Join-Path $d "img$i.jpg"; 'x' | Set-Content $f
      (Get-Item $f).LastWriteTime = (Get-Date).AddDays(-$i)
    }
    Remove-AnciennesImages -Dossier $d -Garder 2
    (Get-ChildItem $d).Name | Sort-Object | Should -Be @('img1.jpg', 'img2.jpg')
  }
}

Describe 'Convert-ImageEcran' {
  BeforeAll { Add-Type -AssemblyName System.Drawing }

  It 'produit une image exactement à la taille de l''écran' {
    $src = Join-Path $TestDrive 'grande.png'
    $bmp = New-Object Drawing.Bitmap 4000, 3000
    $bmp.Save($src, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

    $sortie = Convert-ImageEcran -Source $src -Cache (Join-Path $TestDrive 'cache') -Largeur 1920 -Hauteur 1080
    $img = [Drawing.Image]::FromFile($sortie)
    try {
      $img.Width | Should -Be 1920
      $img.Height | Should -Be 1080
    } finally { $img.Dispose() }
  }

  It 'n''agrandit pas une image plus petite que l''écran' {
    $src = Join-Path $TestDrive 'petite.png'
    $bmp = New-Object Drawing.Bitmap 800, 600
    $bmp.Save($src, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

    $sortie = Convert-ImageEcran -Source $src -Cache (Join-Path $TestDrive 'cache2') -Largeur 1920 -Hauteur 1080
    $img = [Drawing.Image]::FromFile($sortie)
    try { $img.Width | Should -Be 800 } finally { $img.Dispose() }
  }
}
