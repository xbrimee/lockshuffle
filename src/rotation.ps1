# lockshuffle - change le fond d'écran et/ou l'écran de verrouillage.
# Lancé par la tâche planifiée (chaque jour, et à l'ouverture de session), ou à la main :
#   .\rotation.ps1                      image du jour (la même toute la journée)
#   .\rotation.ps1 -Suivante            passe à l'image suivante du dossier
#   .\rotation.ps1 -Image 'plage.jpg'   force une image précise du dossier
[CmdletBinding()]
param(
  [switch]$Suivante,
  [string]$Image = ''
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

function Get-Option($objet, [string]$nom, $defaut) {
  if ($null -ne $objet -and $objet.PSObject.Properties[$nom] -and $null -ne $objet.$nom -and "$($objet.$nom)" -ne '') { return $objet.$nom }
  return $defaut
}

# --- Configuration (écrite par installer.ps1) et état du dernier changement ---
if (-not (Test-Path -LiteralPath $fichierConfig)) { Write-Journal 'ERREUR pas de config.json : lancez installer.cmd'; exit 1 }
$config = Get-Content -LiteralPath $fichierConfig -Raw -Encoding UTF8 | ConvertFrom-Json
$source = [string](Get-Option $config 'source' 'dossier')
$dossier = [string](Get-Option $config 'dossier' '')
$cible = [string](Get-Option $config 'cible' 'tout')
$ajustement = [string](Get-Option $config 'ajustement' 'remplir')
$archive = [string](Get-Option $config 'archive' '')

$etat = $null
if (Test-Path -LiteralPath $fichierEtat) {
  try { $etat = Get-Content -LiteralPath $fichierEtat -Raw -Encoding UTF8 | ConvertFrom-Json } catch { Write-Journal 'état illisible, nouveau départ' }
}
$aujourdhui = Get-Date -Format 'yyyy-MM-dd'
$nouvelEtat = @{
  sac      = @(Get-Option $etat 'sac' @())
  derniere = [string](Get-Option $etat 'derniere' '')
  date     = [string](Get-Option $etat 'date' '')
}

# --- 1. Trouver l'image ---
$chemin = $null
$libelle = ''

if ($source -ne 'dossier' -and -not $Image) {
  try {
    $info = Get-ImageEnLigne -Source $source -Marche ([string](Get-Option $config 'marche' 'fr-FR')) -CleNasa ([string](Get-Option $config 'cleNasa' 'DEMO_KEY'))
    $telechargements = Join-Path $donnees 'telechargements'
    $chemin = Save-ImageDuJour -Image $info -Dossier $telechargements
    Remove-AnciennesImages -Dossier $telechargements -Garder 14
    $description = (@($info.Titre, $info.Credit) | Where-Object { $_ }) -join ' - '
    $libelle = '{0} [{1}]' -f $description, $source
    if ($archive) {
      New-Item -ItemType Directory -Path $archive -Force | Out-Null
      $copie = Join-Path $archive (Split-Path $chemin -Leaf)
      if (-not (Test-Path -LiteralPath $copie)) { Copy-Item -LiteralPath $chemin -Destination $copie }
    }
  } catch {
    Write-Journal ('source {0} indisponible : {1}' -f $source, $_.Exception.Message)
    $chemin = $null
    if (-not $dossier) { exit 0 }   # pas de dossier de secours : on garde le fond actuel
  }
}

if (-not $chemin) {
  $images = @(Get-ImagesDossier -Dossier $dossier)
  if ($images.Count -eq 0) { Write-Journal "ERREUR aucune image dans $dossier"; exit 1 }
  $tirage = Select-ImageDuJour -Images $images -Sac $nouvelEtat.sac -Derniere $nouvelEtat.derniere `
    -DateDerniere $nouvelEtat.date -Aujourdhui $aujourdhui -Suivante:$Suivante -Forcee $Image
  $chemin = Join-Path $dossier $tirage.Choix
  $libelle = $tirage.Choix
  $nouvelEtat = @{ sac = @($tirage.Reste); derniere = $tirage.Choix; date = $aujourdhui }
}

# --- 2. L'appliquer ---
$erreurs = 0
if ($cible -in 'tout', 'bureau') {
  try { Set-FondBureau -Chemin $chemin -Ajustement $ajustement }
  catch { $erreurs++; Write-Journal ('ERREUR bureau : {0}' -f $_.Exception.Message) }
}
if ($cible -in 'tout', 'verrouillage') {
  try {
    $ecran = Get-ResolutionEcran
    $copie = Convert-ImageEcran -Source $chemin -Cache (Join-Path $donnees 'cache') -Largeur $ecran.Largeur -Hauteur $ecran.Hauteur
    Set-EcranVerrouillage -Chemin $copie
    Remove-AnciennesImages -Dossier (Join-Path $donnees 'cache') -Garder 30
  } catch { $erreurs++; Write-Journal ('ERREUR écran de verrouillage : {0}' -f $_.Exception.Message) }
}

$nouvelEtat | ConvertTo-Json | Set-Content -LiteralPath $fichierEtat -Encoding UTF8
if ($erreurs -eq 0) { Write-Journal $libelle }
exit $erreurs
