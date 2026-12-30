@echo off
setlocal
if "%~5"=="" goto :usage
set "FFMPEG=ffmpeg"
if exist "%~dp0..\..\tools\ffmpeg.exe" set "FFMPEG=%~dp0..\..\tools\ffmpeg.exe"
set "OUT=%~6"
if "%OUT%"=="" set "OUT=%~dpn1_delogo%~x1"
"%FFMPEG%" -y -v error -i "%~1" -vf "delogo=x=%~2:y=%~3:w=%~4:h=%~5" -c:v libx264 -crf 18 -preset slow -c:a copy "%OUT%"
if errorlevel 1 (
  echo [FAILED] ffmpeg error. Check input path and rectangle values.
  exit /b 1
)
echo [OK] Output: %OUT%
exit /b 0
:usage
echo Usage: delogo.bat ^<input^> ^<x^> ^<y^> ^<w^> ^<h^> [output]
echo   x,y,w,h: watermark rectangle in pixels, ~4px margin, not touching frame edges.
exit /b 1
