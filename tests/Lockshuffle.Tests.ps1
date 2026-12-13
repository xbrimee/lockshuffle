# Tests Pester 5 :  Invoke-Pester .\tests

BeforeAll {
  Import-Module (Join-Path $PSScriptRoot '..\src\Lockshuffle.psm1') -Force
}

Describe 'Get-ProchaineImage' {
  BeforeAll {
    $images = @('a.jpg', 'b.jpg', 'c.jpg', 'd.jpg', 'e.jpg')
  }

  It 'fait passer toutes les images une fois avant d''en repeter une' {
    $sac = @(); $derniere = ''; $vues = @()
    foreach ($i in 1..$images.Count) {
      $t = Get-ProchaineImage -Images $images -Sac $sac -Derniere $derniere
      $vues += $t.Choix; $sac = @($t.Reste); $derniere = $t.Choix
    }
    ($vues | Sort-Object) -join ',' | Should -Be (($images | Sort-Object) -join ',')
  }

  It 'n''affiche jamais deux fois la meme image d''affilee, meme entre deux tours' {
    $sac = @(); $derniere = ''
    foreach ($i in 1..500) {
      $t = Get-ProchaineImage -Images $images -Sac $sac -Derniere $derniere
      $t.Choix | Should -Not -Be $derniere
      $sac = @($t.Reste); $derniere = $t.Choix
    }
  }

  It 'retire du sac une image supprimee du dossier' {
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

Describe 'Get-TailleRecadrage' {
  It 'coupe les cotes d''une image plus large que l''ecran' {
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

  It 'garde toute l''image quand le format est deja celui de l''ecran' {
    $z = Get-TailleRecadrage -SourceLargeur 3840 -SourceHauteur 2160 -EcranLargeur 1920 -EcranHauteur 1080
    $z.X | Should -Be 0
    $z.Y | Should -Be 0
    $z.Largeur | Should -Be 3840
  }
}

Describe 'Get-ImagesDossier' {
  It 'ne garde que les jpg, jpeg et png' {
    $d = Join-Path $TestDrive 'fonds'
    New-Item -ItemType Directory -Path $d | Out-Null
    'x' | Set-Content (Join-Path $d 'un.jpg')
    'x' | Set-Content (Join-Path $d 'deux.PNG')
    'x' | Set-Content (Join-Path $d 'notes.txt')
    @(Get-ImagesDossier -Dossier $d) | Should -Be @('deux.PNG', 'un.jpg')
  }

  It 'renvoie une liste vide si le dossier n''existe pas' {
    @(Get-ImagesDossier -Dossier (Join-Path $TestDrive 'absent')).Count | Should -Be 0
  }
}

Describe 'Convert-ImageEcran' {
  It 'produit une image exactement a la taille de l''ecran' {
    Add-Type -AssemblyName System.Drawing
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

  It 'n''agrandit pas une image plus petite que l''ecran' {
    Add-Type -AssemblyName System.Drawing
    $src = Join-Path $TestDrive 'petite.png'
    $bmp = New-Object Drawing.Bitmap 800, 600
    $bmp.Save($src, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()

    $sortie = Convert-ImageEcran -Source $src -Cache (Join-Path $TestDrive 'cache2') -Largeur 1920 -Hauteur 1080
    $img = [Drawing.Image]::FromFile($sortie)
    try { $img.Width | Should -Be 800 } finally { $img.Dispose() }
  }
}
