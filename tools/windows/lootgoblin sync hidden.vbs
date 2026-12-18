' Leon's Loot Goblin: runs "LootGoblin sync quiet.bat" (next to this file) with no window, for the scheduled task.
Dim here : here = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
CreateObject("WScript.Shell").Run """" & here & "\LootGoblin sync quiet.bat""", 0, False
