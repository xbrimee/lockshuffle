# lockshuffle - installation pour le compte courant (pas besoin d'etre administrateur).
#   .\installer.ps1 -Dossier "$env:USERPROFILE\Pictures\Verrouillage"
#   .\installer.ps1 -Dossier 'D:\Fonds' -Heure '07:30'
[CmdletBinding()]
param(
  [Parameter(Mandatory)][string]$Dossier,
  [ValidatePattern('^([01]\d|2[0-3]):[0-5]\d$')][string]$Heure = '12:00'
)

$ErrorActionPreference = 'Stop'
$nomTache = 'lockshuffle'
$donnees = Join-Path $env:LOCALAPPDATA 'lockshuffle'
$app = Join-Path $donnees 'app'

$Dossier = (Resolve-Path -LiteralPath $Dossier).Path
Import-Module (Join-Path $PSScriptRoot 'src\Lockshuffle.psm1') -Force
$nb = @(Get-ImagesDossier -Dossier $Dossier).Count
if ($nb -eq 0) { throw "Aucune image .jpg, .jpeg ou .png dans $Dossier" }
if ($nb -eq 1) { Write-Warning 'Une seule image : elle reviendra tous les jours.' }

# 1. Copie des scripts hors du depot : on peut deplacer ou supprimer le clone ensuite.
New-Item -ItemType Directory -Path $app -Force | Out-Null
Copy-Item -Path (Join-Path $PSScriptRoot 'src\*') -Destination $app -Force

# 2. Configuration
@{ dossier = $Dossier; heure = $Heure } | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $donnees 'config.json') -Encoding UTF8

# 3. Tache planifiee : tous les jours a l'heure choisie, rattrapee au demarrage si le PC etait eteint.
$action = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ('"{0}"' -f (Join-Path $app 'lancer.vbs'))
$declencheur = New-ScheduledTaskTrigger -Daily -At $Heure
$reglages = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 5)
$utilisateur = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
Register-ScheduledTask -TaskName $nomTache -Action $action -Trigger $declencheur -Settings $reglages -Principal $utilisateur `
  -Description 'Change l''image de l''ecran de verrouillage chaque jour (lockshuffle).' -Force | Out-Null

# 4. Premiere image tout de suite
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app 'rotation.ps1')

Write-Host "Installe. $nb images, changement tous les jours a $Heure."
Write-Host "Journal : $(Join-Path $donnees 'journal.log')"
