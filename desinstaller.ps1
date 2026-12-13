# lockshuffle - désinstallation.
# Supprime la tâche planifiée, le raccourci du menu Démarrer et le dossier %LOCALAPPDATA%\lockshuffle.
# Vos images et le dossier Images\lockshuffle ne sont jamais touchés.
# Le fond d'écran et l'écran de verrouillage gardent la dernière image affichée.
[CmdletBinding(SupportsShouldProcess)]
param()

$nomTache = 'lockshuffle'
$donnees = Join-Path $env:LOCALAPPDATA 'lockshuffle'
$menu = Join-Path ([Environment]::GetFolderPath('Programs')) 'lockshuffle - image suivante.lnk'

if (Get-ScheduledTask -TaskName $nomTache -ErrorAction SilentlyContinue) {
  if ($PSCmdlet.ShouldProcess($nomTache, 'Supprimer la tâche planifiée')) {
    Unregister-ScheduledTask -TaskName $nomTache -Confirm:$false
  }
}
foreach ($chemin in @($menu, $donnees)) {
  if ((Test-Path -LiteralPath $chemin) -and $PSCmdlet.ShouldProcess($chemin, 'Supprimer')) {
    Remove-Item -LiteralPath $chemin -Recurse -Force
  }
}
Write-Host 'lockshuffle est désinstallé.'
