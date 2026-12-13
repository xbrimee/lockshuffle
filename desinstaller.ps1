# lockshuffle - desinstallation.
# Supprime la tache planifiee et le dossier %LOCALAPPDATA%\lockshuffle (scripts, cache, journal).
# Vos images ne sont jamais touchees. L'ecran de verrouillage garde la derniere image affichee.
[CmdletBinding(SupportsShouldProcess)]
param()

$nomTache = 'lockshuffle'
$donnees = Join-Path $env:LOCALAPPDATA 'lockshuffle'

if (Get-ScheduledTask -TaskName $nomTache -ErrorAction SilentlyContinue) {
  if ($PSCmdlet.ShouldProcess($nomTache, 'Supprimer la tache planifiee')) {
    Unregister-ScheduledTask -TaskName $nomTache -Confirm:$false
  }
}
if (Test-Path -LiteralPath $donnees) {
  if ($PSCmdlet.ShouldProcess($donnees, 'Supprimer le dossier')) {
    Remove-Item -LiteralPath $donnees -Recurse -Force
  }
}
Write-Host 'Desinstalle.'
