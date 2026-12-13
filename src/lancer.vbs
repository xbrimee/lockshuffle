' Lance rotation.ps1 sans faire apparaitre de fenetre PowerShell.
' lancer.vbs            image du jour
' lancer.vbs /suivante  image suivante du dossier (raccourci du menu Demarrer)
dossier = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
options = ""
If WScript.Arguments.Count > 0 Then
  If LCase(WScript.Arguments(0)) = "/suivante" Then options = " -Suivante"
End If
CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dossier & "\rotation.ps1""" & options, 0, False
