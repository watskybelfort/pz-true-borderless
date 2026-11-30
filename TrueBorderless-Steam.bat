@echo off
rem ---------------------------------------------------------------------
rem  True Borderless - Steam launch options wrapper
rem
rem  Paste this into Steam:
rem
rem    Library > Project Zomboid > right click > Properties >
rem    General > Launch Options:
rem
rem      "<full path to this file>" %command%
rem
rem  Keep the quotes. After that it does not matter how you start the
rem  game -- the Play button, a desktop shortcut, Big Picture, a steam://
rem  link -- Steam always comes through here first. No background service,
rem  nothing to remember, nothing to start by hand.
rem
rem  What it does, in order:
rem    1. Puts options.ini into the right state and turns off Windows
rem       Fullscreen Optimizations for the game. Idempotent: running it a
rem       hundred times is the same as running it once.
rem    2. Starts the helper, which waits for the game window, strips its
rem       frame and parks it one pixel off every edge of the monitor so
rem       Windows will not promote it to the fullscreen presentation path.
rem       That one pixel is what makes alt-tab seamless. It exits by
rem       itself when the game closes.
rem    3. Starts the game AND WAITS for it. The waiting matters: it is
rem       what keeps Steam counting playtime and the overlay working.
rem
rem  Full guide: https://github.com/watskybelfort/pz-true-borderless
rem ---------------------------------------------------------------------
setlocal

set "HERE=%~dp0"

rem Run by hand, %* is empty and there is nothing to launch - but the setup
rem steps below used to run anyway: options.ini rewritten, a watcher left
rem waiting for a game nobody started, and then the console closed. From the
rem outside that is indistinguishable from a broken download, so stop here
rem and say what this file is for.
if "%~1"=="" goto noargs

rem %~dp1 is the folder of the first argument, i.e. the game executable
rem Steam just substituted into %command%. That makes the install path a
rem known fact rather than something the helper has to go looking for.
rem
rem It arrives with a trailing backslash, and "C:\some\path\" would escape
rem the closing quote and corrupt the whole command line, so drop it.
set "GAMEDIR=%~dp1"
if defined GAMEDIR if "%GAMEDIR:~-1%"=="\" set "GAMEDIR=%GAMEDIR:~0,-1%"

rem A stale launch option on a machine where the game has moved still names a
rem folder. Touching options.ini and the registry for a game that is not
rem there helps nobody, and the classpath error it would otherwise reach is
rem about a jar file, not about this path.
if defined GAMEDIR if not exist "%GAMEDIR%\" goto nogamedir

powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%TrueBorderless.ps1" -Mode Seamless -GamePath "%GAMEDIR%"

rem -WaitSeconds bounds the wait. Without it, a launch that never reaches
rem the game would leave the helper waiting forever for a window that is
rem never going to exist, and you would have to kill it by hand. With it
rem the helper gives up on its own. Five minutes is plenty even booting a
rem heavy mod list off a slow disk.
start "True Borderless" /min powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%TrueBorderless.ps1" -Mode Watch -WaitSeconds 300

rem Project Zomboid's classpath is relative (".;projectzomboid.jar"), so
rem the game only starts if the working directory is its own folder. Steam
rem already sets that, but running this .bat by hand from somewhere else
rem would kill it with "Failed to find class: zombie/gameStates/MainScreenState".
if defined GAMEDIR if exist "%GAMEDIR%" pushd "%GAMEDIR%"

rem %* is the %command% Steam substituted: the executable path plus its
rem arguments. Running it plain launches it and blocks until it exits.
%*

if defined GAMEDIR if exist "%GAMEDIR%" popd

endlocal
rem Keep the status of the last real command (%* or popd) but stop here, so a
rem normal launch never falls through into the message labels below.
exit /b %errorlevel%

rem ---------------------------------------------------------------------
rem  The two ways this file gets started wrongly. Kept below the exit above
rem  so a normal launch never falls through into them.
rem ---------------------------------------------------------------------
:noargs
echo.
echo  True Borderless - the Steam launch wrapper.
echo.
echo  Steam has to start this file, because it substitutes the game's own
echo  command line into it. Started by hand there is nothing to launch, so
echo  nothing happened: this is not a crash and nothing was changed.
echo.
echo  Put the full path of this file in the game's Launch Options, quotes
echo  and %%command%% included, exactly like this:
echo.
echo      "%HERE%TrueBorderless-Steam.bat" %%command%%
echo.
echo  README.md, "Install", has the steps with the screenshots.
echo.
pause
exit /b 1

:nogamedir
echo.
echo  Steam started this wrapper with a game folder that does not exist:
echo.
echo      %GAMEDIR%
echo.
echo  Project Zomboid has been moved or uninstalled, or the launch option
echo  still points at an old copy. Fix that in Steam: Properties ^>
echo  Installed Files ^> Browse, then the Launch Options. Nothing was
echo  changed here, so there is nothing to undo.
echo.
rem Ten seconds, because Steam is waiting on this window: long enough to
rem read, short enough not to look like a hang.
timeout /t 10 /nobreak >nul 2>&1
exit /b 1
