# lockshuffle - installation pour le compte courant (pas besoin d'être administrateur).
#
# Le plus simple : double-cliquez sur installer.cmd, il pose les questions.
# Ou en une ligne :
#   .\installer.ps1 -Source bing
#   .\installer.ps1 -Source dossier -Dossier "$env:USERPROFILE\Pictures\Fonds" -Cible verrouillage -Heure 07:30
[CmdletBinding()]
param(
  [ValidateSet('dossier', 'bing', 'wikimedia', 'nasa')][string]$Source,
  [string]$Dossier = '',
  [ValidateSet('tout', 'bureau', 'verrouillage')][string]$Cible,
  [ValidatePattern('^([01]\d|2[0-3]):[0-5]\d$')][string]$Heure,
  [ValidateSet('remplir', 'ajuster', 'etirer', 'centrer', 'etendre', 'mosaique')][string]$Ajustement = 'remplir',
  [switch]$Archive,
  [string]$CleNasa = 'DEMO_KEY'
)

$ErrorActionPreference = 'Stop'
$nomTache = 'lockshuffle'
$donnees = Join-Path $env:LOCALAPPDATA 'lockshuffle'
$app = Join-Path $donnees 'app'
Import-Module (Join-Path $PSScriptRoot 'src\Lockshuffle.psm1') -Force

function Read-Choix([string]$question, [string[]]$libelles, [string[]]$valeurs, [int]$defaut = 1) {
  Write-Host ''
  Write-Host $question -ForegroundColor White
  for ($i = 0; $i -lt $libelles.Count; $i++) { Write-Host ('  {0}. {1}' -f ($i + 1), $libelles[$i]) }
  while ($true) {
    $r = Read-Host ('Votre choix [{0}]' -f $defaut)
    if (-not $r) { return $valeurs[$defaut - 1] }
    $n = 0
    if ([int]::TryParse($r, [ref]$n) -and $n -ge 1 -and $n -le $valeurs.Count) { return $valeurs[$n - 1] }
    Write-Host 'Tapez le numéro d''une des options.' -ForegroundColor Yellow
  }
}

$interactif = -not $PSBoundParameters.ContainsKey('Source')
if ($interactif) {
  Write-Host ''
  Write-Host 'lockshuffle : un nouveau fond d''écran chaque jour' -ForegroundColor Cyan
  Write-Host 'Rien n''est envoyé nulle part. Tout reste sur ce PC, dans votre compte.'

  $Source = Read-Choix 'D''où viennent les images ?' @(
    'Mes images, dans un dossier de ce PC (ordre aléatoire, sans répétition)',
    'Bing : la photo du jour de la page d''accueil, en 4K',
    'Wikimedia Commons : la photo du jour, sous licence libre',
    'NASA : la photo d''astronomie du jour'
  ) @('dossier', 'bing', 'wikimedia', 'nasa')

  if ($Source -eq 'dossier') {
    $proposition = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Fonds'
    while ($true) {
      Write-Host ''
      $r = Read-Host "Dossier des images [$proposition]"
      $Dossier = $(if ($r) { $r.Trim('"', ' ') } else { $proposition })
      if (@(Get-ImagesDossier -Dossier $Dossier).Count -gt 0) { break }
      Write-Host "Aucune image .jpg, .jpeg ou .png dans $Dossier." -ForegroundColor Yellow
    }
  }

  $Cible = Read-Choix 'Où mettre l''image ?' @(
    'Bureau et écran de verrouillage',
    'Bureau seulement',
    'Écran de verrouillage seulement'
  ) @('tout', 'bureau', 'verrouillage')

  Write-Host ''
  while ($true) {
    $r = Read-Host 'À quelle heure changer d''image chaque jour ? [08:00]'
    $Heure = $(if ($r) { $r.Trim() } else { '08:00' })
    if ($Heure -match '^([01]\d|2[0-3]):[0-5]\d$') { break }
    Write-Host 'Format attendu : HH:MM, par exemple 08:00.' -ForegroundColor Yellow
  }

  if ($Source -ne 'dossier') {
    $Archive = (Read-Choix 'Garder une copie de chaque image du jour dans Images\lockshuffle ?' @('Non', 'Oui') @('non', 'oui')) -eq 'oui'
  }
}

if (-not $Cible) { $Cible = 'tout' }
if (-not $Heure) { $Heure = '08:00' }
if ($Source -eq 'dossier') {
  if (-not $Dossier) { throw 'Avec -Source dossier, indiquez -Dossier.' }
  $Dossier = (Resolve-Path -LiteralPath $Dossier).Path
  $nb = @(Get-ImagesDossier -Dossier $Dossier).Count
  if ($nb -eq 0) { throw "Aucune image .jpg, .jpeg ou .png dans $Dossier" }
}
$dossierArchive = ''
if ($Archive) { $dossierArchive = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'lockshuffle' }

# 1. Copie des scripts hors du dossier téléchargé : on peut le supprimer ensuite.
New-Item -ItemType Directory -Path $app -Force | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot 'src\*') -Destination $app -Force

# 2. Configuration
[ordered]@{
  source     = $Source
  dossier    = $Dossier
  cible      = $Cible
  heure      = $Heure
  ajustement = $Ajustement
  archive    = $dossierArchive
  marche     = (Get-Culture).Name
  cleNasa    = $CleNasa
} | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $donnees 'config.json') -Encoding UTF8

# 3. Tâche planifiée : chaque jour à l'heure choisie (rattrapée si le PC était éteint),
#    et une minute après l'ouverture de session pour remettre l'image du jour.
$utilisateur = [Security.Principal.WindowsIdentity]::GetCurrent().Name
$action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('"{0}"' -f (Join-Path $app 'lancer.vbs'))
$chaqueJour = New-ScheduledTaskTrigger -Daily -At $Heure
$ouverture = New-ScheduledTaskTrigger -AtLogOn -User $utilisateur
$ouverture.Delay = 'PT1M'
$reglages = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
  -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
$principal = New-ScheduledTaskPrincipal -UserId $utilisateur -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName $nomTache -Action $action -Trigger @($chaqueJour, $ouverture) -Settings $reglages `
  -Principal $principal -Description 'Nouveau fond d''écran chaque jour (lockshuffle).' -Force | Out-Null

# 4. Raccourci « Image suivante » dans le menu Démarrer (utile avec un dossier d'images)
$menu = Join-Path ([Environment]::GetFolderPath('Programs')) 'lockshuffle - image suivante.lnk'
if ($Source -eq 'dossier') {
  $raccourci = (New-Object -ComObject WScript.Shell).CreateShortcut($menu)
  $raccourci.TargetPath = 'wscript.exe'
  $raccourci.Arguments = ('"{0}" /suivante' -f (Join-Path $app 'lancer.vbs'))
  $raccourci.Description = 'Passer à l''image suivante'
  $raccourci.Save()
} elseif (Test-Path -LiteralPath $menu) { Remove-Item -LiteralPath $menu }

# 5. Première image tout de suite
Write-Host ''
Write-Host 'Mise en place de la première image...'
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app 'rotation.ps1')
$derniere = Get-Content -LiteralPath (Join-Path $donnees 'journal.log') -Tail 1 -Encoding UTF8 -ErrorAction SilentlyContinue

Write-Host ''
Write-Host 'C''est installé.' -ForegroundColor Green
Write-Host "  Image du jour : $derniere"
Write-Host "  Changement    : tous les jours à $Heure"
Write-Host "  Journal       : $(Join-Path $donnees 'journal.log')"
Write-Host '  Pour tout enlever : desinstaller.cmd'
