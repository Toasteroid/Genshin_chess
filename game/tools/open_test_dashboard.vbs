' 无控制台隐藏启动测试调度台托盘后端
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
toolsDir = fso.GetParentFolderName(WScript.ScriptFullName)
sh.CurrentDirectory = toolsDir
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & toolsDir & "\test_scheduler_tray.ps1"""
sh.Run cmd, 0, False
