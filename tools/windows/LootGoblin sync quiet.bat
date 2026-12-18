@echo off
rem Leon's Loot Goblin: keeps D:\git\leon-s-loot-goblin the same as GitHub's main, quietly (the scheduled task runs it),
rem then copies addon\LootGoblin into the WoW AddOns folder so the game has the newest files.
rem A fast-forward pull only. Nothing is deleted. The log is D:\git\local\leon-s-loot-goblin\lootgoblin-sync.log,
rem outside the repo, so a pull never touches it. The addon copy only adds and updates files.
rem In game, /reload picks up changed files. New files need a full restart of WoW.
setlocal
set ROOT=D:\git\leon-s-loot-goblin
set LOGDIR=D:\git\local\leon-s-loot-goblin
set LOG=%LOGDIR%\lootgoblin-sync.log
set ADDON=F:\World of Warcraft\_forever_\Interface\AddOns\LootGoblin
if not exist "%LOGDIR%" mkdir "%LOGDIR%"
where git >nul 2>nul || (echo %date% %time% Git isn't on PATH>>"%LOG%" & exit /b 1)
if not exist "%ROOT%\.git" (echo %date% %time% %ROOT% is not a git repo. Clone it once: git clone https://github.com/geckoz3/leon-s-loot-goblin D:\git\leon-s-loot-goblin>>"%LOG%" & exit /b 1)
git -C "%ROOT%" pull --ff-only -q origin main >>"%LOG%" 2>&1 || exit /b 1
echo %date% %time% pulled>>"%LOG%"

if not exist "%ROOT%\addon\LootGoblin\LootGoblin.toc" (echo %date% %time% addon\LootGoblin not found in the repo, nothing copied>>"%LOG%" & exit /b 1)
if not exist "%ADDON%\.." (echo %date% %time% WoW AddOns folder not found, nothing copied>>"%LOG%" & exit /b 1)
robocopy "%ROOT%\addon\LootGoblin" "%ADDON%" /E /NJH /NJS /NDL /NP /R:2 /W:5 >"%TEMP%\lootgoblin-copy.txt" 2>&1
set RC=%ERRORLEVEL%
if %RC% GEQ 8 (echo %date% %time% addon copy failed, robocopy code %RC%>>"%LOG%" & type "%TEMP%\lootgoblin-copy.txt">>"%LOG%" & exit /b 1)
if %RC% NEQ 0 echo %date% %time% addon files copied to WoW>>"%LOG%"
exit /b 0
