' Miu launcher (no console window): wscript Iskra.vbs
' Started through WMI, so Miu is never a child of whatever opened her (she outlives a closed terminal).
Set fso = CreateObject("Scripting.FileSystemObject")
root = fso.GetParentFolderName(WScript.ScriptFullName)
godot = fso.GetParentFolderName(root) & "\tools\godot\Godot_v4.7.2-stable_win64.exe"
light = root & "\bin\miu.exe"                        ' same engine without the editor: less memory (tools/build.sh copies it)
cmd = """" & godot & """ --path """ & root & "\godot"" --position -9000,-9000"      ' off-screen while loading, so the empty window can't catch the mouse
If fso.FileExists(light) And fso.FileExists(root & "\bin\miu.pck") Then cmd = """" & light & """ --position -9000,-9000"   ' exported: release engine + bin/miu.pck (tools/export.sh)
pid = 0 : ok = 1
On Error Resume Next
ok = GetObject("winmgmts:\\.\root\cimv2:Win32_Process").Create(cmd, root, Null, pid)
If Err.Number <> 0 Or ok <> 0 Then
  Err.Clear
  CreateObject("WScript.Shell").Run cmd, 4, False
End If
