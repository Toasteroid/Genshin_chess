' Hidden launcher for Genshin Chess test scheduler tray backend (ASCII + CRLF)
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
toolsDir = fso.GetParentFolderName(WScript.ScriptFullName)
sh.CurrentDirectory = toolsDir
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & toolsDir & "\test_scheduler_tray.ps1"""
sh.Run cmd, 0, False
