# lockshuffle - change l'image de l'ecran de verrouillage.
# Lance chaque jour par la tache planifiee (voir installer.ps1), ou a la main :
#   .\rotation.ps1                      prochaine image du sac
#   .\rotation.ps1 -Image 'plage.jpg'   force une image precise
#   .\rotation.ps1 -Dossier 'D:\Fonds'  utilise un autre dossier que celui de la config
[CmdletBinding()]
param(
  [string]$Image = '',
  [string]$Dossier = ''
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'Lockshuffle.psm1') -Force

$donnees = Join-Path $env:LOCALAPPDATA 'lockshuffle'
$fichierConfig = Join-Path $donnees 'config.json'
$fichierEtat = Join-Path $donnees 'etat.json'
$journal = Join-Path $donnees 'journal.log'
New-Item -ItemType Directory -Path $donnees -Force | Out-Null

function Write-Journal([string]$texte) {
  '{0}  {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm'), $texte | Add-Content -LiteralPath $journal -Encoding UTF8
}

if (-not $Dossier -and (Test-Path -LiteralPath $fichierConfig)) {
  $Dossier = [string](Get-Content -LiteralPath $fichierConfig -Raw | ConvertFrom-Json).dossier
}
if (-not $Dossier) { Write-Journal 'ERREUR aucun dossier d''images configure'; exit 1 }

$images = @(Get-ImagesDossier -Dossier $Dossier)
if ($images.Count -eq 0) { Write-Journal "ERREUR aucune image dans $Dossier"; exit 1 }

$sac = @(); $derniere = ''
if (Test-Path -LiteralPath $fichierEtat) {
  try {
    $etat = Get-Content -LiteralPath $fichierEtat -Raw | ConvertFrom-Json
    $sac = @($etat.sac); $derniere = [string]$etat.derniere
  } catch { Write-Journal 'etat illisible, nouveau tirage' }
}

$tirage = Get-ProchaineImage -Images $images -Sac $sac -Derniere $derniere -Forcee $Image

try {
  $ecran = Get-ResolutionEcran
  $copie = Convert-ImageEcran -Source (Join-Path $Dossier $tirage.Choix) -Cache (Join-Path $donnees 'cache') `
    -Largeur $ecran.Largeur -Hauteur $ecran.Hauteur
  Set-EcranVerrouillage -Chemin $copie

  @{ sac = @($tirage.Reste); derniere = $tirage.Choix } | ConvertTo-Json | Set-Content -LiteralPath $fichierEtat -Encoding UTF8
  Write-Journal ('{0} ({1}x{2})' -f $tirage.Choix, $ecran.Largeur, $ecran.Hauteur)
} catch {
  Write-Journal ('ERREUR {0} : {1}' -f $tirage.Choix, $_.Exception.Message)
  exit 1
}
