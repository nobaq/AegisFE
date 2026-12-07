@echo off
rem Lance AegisFE d'un double-clic, sans ouvrir l'editeur Godot.
rem Godot est cherche dans l'atelier : <atelier>\Outils\Godot (le projet est dans <atelier>\Projets\AegisFE).
chcp 65001 >nul
setlocal
set "GODOT="
for %%F in ("%~dp0..\..\Outils\Godot\Godot_v4*_win64.exe") do set "GODOT=%%~fF"
if "%~1"=="--verifier" (
  echo Godot : %GODOT%
  exit /b 0
)
if not defined GODOT (
  echo Godot est introuvable dans %~dp0..\..\Outils\Godot
  echo Placez Godot 4 dans ce dossier, ou ouvrez le projet depuis Godot.
  pause
  exit /b 1
)
start "" "%GODOT%" --path "%~dp0."
