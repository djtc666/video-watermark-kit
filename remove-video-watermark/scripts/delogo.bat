@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem ============================================================================
rem  delogo.bat  -  remove a fixed-position watermark from a video
rem  ----------------------------------------------------------------------------
rem  Project : video-watermark-kit          License : MIT
rem  Version : 2.0.0                        Engine  : FFmpeg
rem ----------------------------------------------------------------------------
rem  Handles watermarks that stay inside a FIXED rectangular area of the frame:
rem  corner platform logos, TV station bugs, semi-transparent trial marks.
rem
rem  Guarantees
rem    * The source file is NEVER modified. Output is always a new file.
rem    * Audio is stream-copied, so the original soundtrack stays untouched.
rem    * The rectangle is checked against the real frame size BEFORE FFmpeg is
rem      called, so you get an actionable message instead of a cryptic crash.
rem    * An existing output file is never overwritten unless you pass /y.
rem
rem  Exit codes
rem     0  success
rem     1  usage / help requested
rem     2  FFmpeg or FFprobe not found
rem     3  input file or folder not found
rem     4  invalid parameters (bad numbers, rectangle outside the frame)
rem     5  FFmpeg returned an error
rem     6  output could not be written (missing folder / permission / exists)
rem ============================================================================

set "TOOL=delogo.bat"
set "VER=2.0.0"

rem -- ANSI colours (Windows 10+). Cleared when the terminal cannot do it. ---
set "ESC="
for /f %%a in ('echo prompt $E ^| cmd 2^>nul') do set "ESC=%%a"
set "R0=!ESC![0m"
set "RG=!ESC![92m"
set "RY=!ESC![93m"
set "RR=!ESC![91m"
set "RC=!ESC![96m"
set "RD=!ESC![90m"
if not defined ESC (
  set "R0="
  set "RG="
  set "RY="
  set "RR="
  set "RC="
  set "RD="
)

rem -- defaults ---------------------------------------------------------------
set "QUIET=0"
set "DRYRUN=0"
set "PREVIEW=0"
set "AUTOYES=0"
set "SHOWHELP=0"
set "METHOD=delogo"
set "MARGIN=4"
set "CRF=18"
set "VPRESET=slow"
set "VCODEC=libx264"
set "START="
set "END="
set "OUTFILE="
set "LOGFILE="
set "BATCHROOT="
set "INPUT="
set "RX="
set "RYX="
set "RW="
set "RH="
set "ARGC=0"

rem ---------------------------------------------------------------------------
rem  1. Parse arguments
rem ---------------------------------------------------------------------------
:parse
if "%~1"=="" goto parse_done
set "A=%~1"
set "F0=!A:~0,1!"
if not "!F0!"=="/" if not "!F0!"=="-" goto parse_positional
goto parse_switch

:parse_positional
set /a ARGC+=1
if !ARGC! equ 1 set "INPUT=%~f1"
if !ARGC! equ 2 set "RX=%~1"
if !ARGC! equ 3 set "RYX=%~1"
if !ARGC! equ 4 set "RW=%~1"
if !ARGC! equ 5 set "RH=%~1"
if !ARGC! equ 6 set "OUTFILE=%~f1"
if !ARGC! gtr 6 echo !RR![warn] ignoring unexpected extra argument: %~1!R0!
shift
goto parse

:parse_switch
set "K="
set "V="
for /f "usebackq tokens=1,* delims==" %%k in ('!A:~1!') do (
  set "K=%%k"
  set "V=%%l"
)
if not defined K (
  echo !RR![error] bad switch: !A!!R0!
  exit /b 1
)
rem -- switches without a value -----------------------------------------------
if /i "!K!"=="?"         (set "SHOWHELP=1" & goto next)
if /i "!K!"=="help"      (set "SHOWHELP=1" & goto next)
if /i "!K!"=="v"         goto show_version
if /i "!K!"=="version"   goto show_version
if /i "!K!"=="y"         (set "AUTOYES=1" & goto next)
if /i "!K!"=="quiet"     (set "QUIET=1" & goto next)
if /i "!K!"=="dry-run"   (set "DRYRUN=1" & goto next)
if /i "!K!"=="preview"   (set "PREVIEW=1" & goto next)
if /i "!K!"=="no-margin" (set "MARGIN=0" & goto next)
rem -- switches that take a value ---------------------------------------------
if /i "!K!"=="method"  (set "REQ=method" & goto val_get)
if /i "!K!"=="preset"  (set "REQ=preset" & goto val_get)
if /i "!K!"=="codec"   (set "REQ=codec"  & goto val_get)
if /i "!K!"=="log"     (set "REQ=log"    & goto val_get)
if /i "!K!"=="batch"   (set "REQ=batch"  & goto val_get)
if /i "!K!"=="out"     (set "REQ=out"    & goto val_get)
if /i "!K!"=="margin"  (set "REQ=margin" & goto val_get)
if /i "!K!"=="crf"     (set "REQ=crf"    & goto val_get)
if /i "!K!"=="start"   (set "REQ=start"  & goto val_get)
if /i "!K!"=="end"     (set "REQ=end"    & goto val_get)
echo !RR![error] unknown switch: !A!!R0!
echo !RD!        Run  !TOOL! /?  for the full option list.!R0!
exit /b 1

rem -- cmd.exe splits "key=value" into two arguments, because "=" is one of its
rem    argument separators. So when V came back empty the value is simply the
rem    next argument; pull it in. This makes /method=crop, /method crop and
rem    "/method=crop" all behave identically.
:val_get
if defined V goto val_apply
shift
if "%~1"=="" goto val_missing
set "V=%~1"
:val_apply
if /i "!REQ!"=="method" (set "METHOD=!V!" & goto next)
if /i "!REQ!"=="preset" (set "VPRESET=!V!" & goto next)
if /i "!REQ!"=="codec"  (set "VCODEC=!V!" & goto next)
if /i "!REQ!"=="log"    (set "LOGFILE=!V!" & goto next)
if /i "!REQ!"=="batch"  (for %%f in ("!V!") do set "BATCHROOT=%%~ff" & goto next)
if /i "!REQ!"=="out"    (for %%f in ("!V!") do set "OUTFILE=%%~ff" & goto next)
if /i "!REQ!"=="margin" (set "NUMV=!V!" & set "NUMN=margin" & set "NUMD=MARGIN" & goto val_num)
if /i "!REQ!"=="crf"    (set "NUMV=!V!" & set "NUMN=crf"    & set "NUMD=CRF"    & goto val_num)
if /i "!REQ!"=="start"  (set "NUMV=!V!" & set "NUMN=start"  & set "NUMD=START"  & goto val_num)
if /i "!REQ!"=="end"    (set "NUMV=!V!" & set "NUMN=end"    & set "NUMD=END"    & goto val_num)
goto next

:val_num
call :need_num "!NUMV!" !NUMN!
if errorlevel 4 exit /b 4
set "!NUMD!=!NUMV!"
goto next

:val_missing
echo !RR![error] the !REQ! switch needs a value.!R0!
exit /b 1

:next
shift
goto parse

:parse_done
if "!SHOWHELP!"=="1" goto usage
if !ARGC! equ 0 goto usage
if not defined INPUT (
  echo !RR![error] missing the input file or folder.!R0!
  exit /b 1
)
if not defined RX (
  echo !RR![error] missing the watermark rectangle: x y w h are required.!R0!
  echo !RD!        Run  !TOOL! /?  for details.!R0!
  exit /b 1
)
if not defined RW (
  echo !RR![error] missing w and h. The rectangle needs all four numbers.!R0!
  exit /b 1
)

rem ---------------------------------------------------------------------------
rem  2. Locate FFmpeg and FFprobe
rem     .\tools -> ..\..\tools -> PATH -> winget -> scoop -> chocolatey -> C:\ffmpeg
rem ---------------------------------------------------------------------------
set "FFMPEG="
set "FFPROBE="

if exist "%~dp0tools\ffmpeg.exe"  set "FFMPEG=%~dp0tools\ffmpeg.exe"
if exist "%~dp0tools\ffprobe.exe" set "FFPROBE=%~dp0tools\ffprobe.exe"
if exist "%~dp0..\..\tools\ffmpeg.exe"  set "FFMPEG=%~dp0..\..\tools\ffmpeg.exe"
if exist "%~dp0..\..\tools\ffprobe.exe" set "FFPROBE=%~dp0..\..\tools\ffprobe.exe"

for /f "delims=" %%p in ('where ffmpeg 2^>nul') do if not defined FFMPEG set "FFMPEG=%%p"
for /f "delims=" %%p in ('where ffprobe 2^>nul') do if not defined FFPROBE set "FFPROBE=%%p"

if defined FFMPEG goto find_ffprobe
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Packages" (
  for /f "delims=" %%p in ('cmd /c "dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\ffmpeg.exe" 2^>nul"') do if not defined FFMPEG set "FFMPEG=%%p"
)
:find_ffprobe
if defined FFPROBE goto find_other
if exist "%LOCALAPPDATA%\Microsoft\WinGet\Packages" (
  for /f "delims=" %%p in ('cmd /c "dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\ffprobe.exe" 2^>nul"') do if not defined FFPROBE set "FFPROBE=%%p"
)
:find_other
if not defined FFMPEG if exist "%ProgramFiles%\ffmpeg\bin\ffmpeg.exe" set "FFMPEG=%ProgramFiles%\ffmpeg\bin\ffmpeg.exe"
if not defined FFPROBE if exist "%ProgramFiles%\ffmpeg\bin\ffprobe.exe" set "FFPROBE=%ProgramFiles%\ffmpeg\bin\ffprobe.exe"
if not defined FFMPEG if exist "%USERPROFILE%\scoop\apps\ffmpeg\current\bin\ffmpeg.exe" set "FFMPEG=%USERPROFILE%\scoop\apps\ffmpeg\current\bin\ffmpeg.exe"
if not defined FFPROBE if exist "%USERPROFILE%\scoop\apps\ffmpeg\current\bin\ffprobe.exe" set "FFPROBE=%USERPROFILE%\scoop\apps\ffmpeg\current\bin\ffprobe.exe"
if not defined FFMPEG if exist "C:\ffmpeg\bin\ffmpeg.exe" set "FFMPEG=C:\ffmpeg\bin\ffmpeg.exe"
if not defined FFPROBE if exist "C:\ffmpeg\bin\ffprobe.exe" set "FFPROBE=C:\ffmpeg\bin\ffprobe.exe"
if defined ChocolateyInstall (
  if not defined FFMPEG if exist "%ChocolateyInstall%\bin\ffmpeg.exe" set "FFMPEG=%ChocolateyInstall%\bin\ffmpeg.exe"
  if not defined FFPROBE if exist "%ChocolateyInstall%\bin\ffprobe.exe" set "FFPROBE=%ChocolateyInstall%\bin\ffprobe.exe"
)
if defined FFMPEG if not defined FFPROBE for %%f in ("!FFMPEG!") do if exist "%%~dpf\ffprobe.exe" set "FFPROBE=%%~dpf\ffprobe.exe"

if not defined FFMPEG (
  echo !RR![error] FFmpeg was not found on this computer.!R0!
  echo.
  echo !RD!  Install it with one command:!R0!
  echo         winget install Gyan.FFmpeg
  echo.
  echo !RD!  Or drop the two binaries beside this kit. They are then found!R0!
  echo !RD!  automatically, with no PATH configuration at all:!R0!
  echo         %~dp0..\..\tools\ffmpeg.exe
  echo         %~dp0..\..\tools\ffprobe.exe
  exit /b 2
)
if not defined FFPROBE (
  echo !RR![error] FFmpeg was found but FFprobe is missing beside it.!R0!
  echo !RD!        Install a complete build: winget install Gyan.FFmpeg!R0!
  exit /b 2
)

set "FV="
for /f "tokens=3" %%v in ('"!FFMPEG!" -version 2^>nul') do if not defined FV set "FV=%%v"
call :say "!RC![env] FFmpeg !FV!!RD!  [!FFMPEG!]!R0!"

rem ---------------------------------------------------------------------------
rem  3. Route: batch (folder) or single file
rem     Passing a folder as the input turns on batch mode automatically.
rem ---------------------------------------------------------------------------
if not exist "!INPUT!" (
  echo !RR![error] input not found: !INPUT!!R0!
  exit /b 3
)
if defined BATCHROOT goto batch_main
if not exist "!INPUT!\" goto single_main
set "BATCHROOT=!INPUT!"

:batch_main
if not exist "!BATCHROOT!\" (
  echo !RR![error] not a folder: !BATCHROOT!!R0!
  exit /b 3
)
set "BCOUNT=0"
for %%e in (mp4 mkv mov avi wmv m4v ts flv webm) do (
  for /f "delims=" %%f in ('dir /b /s "!BATCHROOT!\*.%%e" 2^>nul') do set /a BCOUNT+=1
)
if !BCOUNT! equ 0 (
  echo !RY![warn] no video files found under !BATCHROOT!!R0!
  exit /b 3
)
echo !RG![batch] !BCOUNT! video(s) found. The same rectangle is applied to each.!R0!
echo !RD!        An explicit output path is ignored here: every file gets its own.!R0!
set "OUTFILE="
set "BIDX=0"
set "BOK=0"
set "BFAIL=0"
for %%e in (mp4 mkv mov avi wmv m4v ts flv webm) do (
  for /f "delims=" %%f in ('dir /b /s "!BATCHROOT!\*.%%e" 2^>nul') do (
    set /a BIDX+=1
    echo.
    echo !RC![!BIDX!/!BCOUNT!]!R0! %%f
    call :run_one "%%f"
    if errorlevel 1 (set /a BFAIL+=1) else (set /a BOK+=1)
  )
)
echo.
echo !RG![batch finished] ok=!BOK!  failed=!BFAIL!!R0!
if !BFAIL! gtr 0 exit /b 5
exit /b 0

:single_main
call :run_one "!INPUT!"
exit /b !ERRORLEVEL!

rem ============================================================================
rem  run_one <source>  -  the worker, shared by single and batch mode
rem ============================================================================
:run_one
set "SRC=%~1"
set "DST="
if not exist "!SRC!" (
  echo !RR![error] input not found: !SRC!!R0!
  exit /b 3
)

rem -- 4a. Probe the real stream properties ----------------------------------
set "VW="
set "VH="
set "VCN="
set "FPS="
set "VDUR="
set "ACN="
call :probe_video
call :probe_audio

if not defined VW (
  echo !RR![error] could not read a video stream from: !SRC!!R0!
  echo !RD!        Is the file intact, and is it really a video?!R0!
  exit /b 4
)
call :say "!RC![probe] !VW! x !VH!  video=!VCN!  audio=!ACN!  fps=!FPS!  duration=!VDUR!!R0!"

rem -- 4b. Validate the rectangle --------------------------------------------
call :need_num "!RX!" x
if errorlevel 4 exit /b 4
call :need_num "!RYX!" y
if errorlevel 4 exit /b 4
call :need_num "!RW!" w
if errorlevel 4 exit /b 4
call :need_num "!RH!" h
if errorlevel 4 exit /b 4

set /a _rx=!RX!
set /a _ry=!RYX!
set /a _rw=!RW!
set /a _rh=!RH!
if !_rw! leq 0 ( echo !RR![error] w must be greater than 0.!R0! & exit /b 4 )
if !_rh! leq 0 ( echo !RR![error] h must be greater than 0.!R0! & exit /b 4 )

rem -- 4c. Apply the margin, then clamp inside the real frame -----------------
set /a FX=_rx-MARGIN
set /a FY=_ry-MARGIN
set /a FW=_rw+MARGIN*2
set /a FH=_rh+MARGIN*2
if !MARGIN! gtr 0 call :say "!RC![margin] box grown by !MARGIN! px per side: x=!FX! y=!FY! w=!FW! h=!FH!!R0!"

if /i not "!METHOD!"=="crop" (
  if !FX! lss 1 set "FX=1"
  if !FY! lss 1 set "FY=1"
  set /a MAXX=VW-FW-1
  set /a MAXY=VH-FH-1
  if !MAXX! lss 1 (
    echo !RR![error] the box is !FW! px wide but the frame is only !VW! px.!R0!
    echo !RD!        Reduce w, or lower /margin.!R0!
    exit /b 4
  )
  if !MAXY! lss 1 (
    echo !RR![error] the box is !FH! px tall but the frame is only !VH! px.!R0!
    echo !RD!        Reduce h, or lower /margin.!R0!
    exit /b 4
  )
  if !FX! gtr !MAXX! (
    echo !RR![error] x=!FX! is too far right. With w=!FW! in a !VW! px frame, x may be 1..!MAXX!!R0!
    echo !RD!        delogo needs at least 1 px of real picture around the box.!R0!
    exit /b 4
  )
  if !FY! gtr !MAXY! (
    echo !RR![error] y=!FY! is too low. With h=!FH! in a !VH! px frame, y may be 1..!MAXY!!R0!
    echo !RD!        delogo needs at least 1 px of real picture around the box.!R0!
    exit /b 4
  )
)

rem -- 4d. Decide the output path --------------------------------------------
if not defined OUTFILE (
  for %%f in ("!SRC!") do set "DST=%%~dpnf_delogo.mp4"
) else (
  set "DST=!OUTFILE!"
)
for %%f in ("!DST!") do set "OUTDIR=%%~dpf"
if not exist "!OUTDIR!" (
  echo !RR![error] output folder does not exist: !OUTDIR!!R0!
  echo !RD!        Create it first, or choose a different output path.!R0!
  exit /b 6
)
for %%a in ("!SRC!") do for %%b in ("!DST!") do if /i "%%~fa"=="%%~fb" (
  echo !RR![error] output resolves to the input file. Refusing to touch the source.!R0!
  exit /b 4
)
set "OVER=-n"
if "!AUTOYES!"=="1" set "OVER=-y"
if exist "!DST!" if "!AUTOYES!"=="0" if not "!DRYRUN!"=="1" (
  echo !RR![error] output already exists: !DST!!R0!
  echo !RD!        Pass /y to replace it, or choose another output path.!R0!
  exit /b 6
)

rem -- 4e. Optional time window ----------------------------------------------
set "TIMELINE="
if defined START if not defined END (
  echo !RR![error] /start= needs /end= too, so the window has a closing edge.!R0!
  exit /b 4
)
if defined END (
  if not defined START set "START=0"
  set "TIMELINE=:enable='between(t,!START!,!END!)'"
  call :say "!RC![window] filtering only between !START! s and !END! s!R0!"
)

rem -- 4f. Build the filtergraph ---------------------------------------------
set "VF="
set "VFP="
if /i "!METHOD!"=="delogo" set "VF=delogo=x=!FX!:y=!FY!:w=!FW!:h=!FH!!TIMELINE!"
if /i "!METHOD!"=="blur" (
  set "VFP=[0:v]split=2[base][reg];[reg]"
  set "VF=crop=!FW!:!FH!:!FX!:!FY!,boxblur=12:2[fixed];[base][fixed]overlay=!FX!:!FY!"
)
if /i "!METHOD!"=="cover" set "VF=drawbox=x=!FX!:y=!FY!:w=!FW!:h=!FH!:color=black@1.0:t=fill!TIMELINE!"
if /i "!METHOD!"=="crop" (
  call :build_crop
  if errorlevel 4 exit /b 4
)
if not defined VF (
  echo !RR![error] unknown /method=!METHOD!!R0!
  echo !RD!        Valid values: delogo ^| crop ^| blur ^| cover!R0!
  exit /b 4
)

rem -- 4g. Container-aware encoding flags ------------------------------------
set "ACMD=-c:a copy"
if not defined ACN set "ACMD="
set "MOVF="
for %%f in ("!DST!") do (
  if /i "%%~xf"==".mp4" set "MOVF=-movflags +faststart"
  if /i "%%~xf"==".m4v" set "MOVF=-movflags +faststart"
  if /i "%%~xf"==".mov" set "MOVF=-movflags +faststart"
)

set "FCMD=-hide_banner !OVER! -v warning -stats -i "!SRC!" -vf "!VFP!!VF!" -c:v !VCODEC! -crf !CRF! -preset !VPRESET! !ACMD! !MOVF! "!DST!""

if "!DRYRUN!"=="1" (
  echo.
  echo !RY![dry-run] this command was NOT executed:!R0!
  echo !RD!"!FFMPEG!" !FCMD!!R0!
  exit /b 0
)

rem -- 4h. Run ---------------------------------------------------------------
echo.
echo !RG![run] method=!METHOD!  codec=!VCODEC!  crf=!CRF!  preset=!VPRESET!!R0!
echo !RD!      output: !DST!!R0!

set "T0=0"
call :stamp T0

if defined LOGFILE (
  "!FFMPEG!" !FCMD! > "!LOGFILE!" 2>&1
) else (
  "!FFMPEG!" !FCMD!
)
set "FFRC=!ERRORLEVEL!"

if not "!FFRC!"=="0" (
  echo.
  echo !RR![error] FFmpeg exited with code !FFRC!!R0!
  if defined LOGFILE echo !RD!        Transcript: !LOGFILE!!R0!
  echo !RD!        Usual causes: the box touches a frame edge, an unusual container,!R0!
  echo !RD!        or /codec= is not available in this FFmpeg build.!R0!
  echo !RD!        Check the exact command with /dry-run, or try /method=crop.!R0!
  exit /b 5
)
if not exist "!DST!" (
  echo !RR![error] FFmpeg reported success but no output file exists.!R0!
  exit /b 6
)

rem -- 4i. Report ------------------------------------------------------------
set "T1=0"
call :stamp T1
set /a ELAPSED=T1-T0
if !ELAPSED! lss 0 set /a ELAPSED+=86400

call :fsize "!SRC!" SZ_IN
call :fsize "!DST!"  SZ_OUT

echo.
echo !RG![ok] watermark removed!R0!
echo !RD!     file  :!R0! !DST!
echo !RD!     size  :!R0! !SZ_IN!  -^>  !SZ_OUT!
echo !RD!     encode:!R0! !ELAPSED! s
echo !RD!     region:!R0! x=!FX! y=!FY! w=!FW! h=!FH!  method !METHOD!
if /i "!METHOD!"=="delogo" echo !RD!             delogo interpolates, so over sharp lines a soft patch can remain.!R0!

if "!PREVIEW!"=="1" call :make_preview
exit /b 0

rem ============================================================================
rem  Subroutines
rem ============================================================================

rem -- probe_video : one ffprobe call, parses every field we need -------------
rem     The command is wrapped in cmd /c "..." on purpose: a quoted path
rem     argument inside a bare for /f command string is silently dropped by
rem     cmd's own quote handling, so the wrapper is what makes capture work.
:probe_video
for /f "delims=" %%L in ('cmd /c ""!FFPROBE!" -v error -select_streams v:0 -show_entries stream=width,height,codec_name,r_frame_rate -show_entries format=duration -of default=noprint_wrappers=1 "%SRC%" 2^>nul"') do (
  for /f "usebackq tokens=1,* delims==" %%A in ('%%L') do (
    if /i "%%A"=="width"        set "VW=%%B"
    if /i "%%A"=="height"       set "VH=%%B"
    if /i "%%A"=="codec_name"   set "VCN=%%B"
    if /i "%%A"=="r_frame_rate" set "FPS=%%B"
    if /i "%%A"=="duration"     set "VDUR=%%B"
  )
)
exit /b 0

rem -- probe_audio : is there an audio stream to copy? -----------------------
:probe_audio
for /f "delims=" %%L in ('cmd /c ""!FFPROBE!" -v error -select_streams a:0 -show_entries stream=codec_name -of default=noprint_wrappers=1 "%SRC%" 2^>nul"') do (
  for /f "usebackq tokens=1,* delims==" %%A in ('%%L') do if /i "%%A"=="codec_name" set "ACN=%%B"
)
exit /b 0

rem -- build_crop : discard the band that holds the box, keeping the larger
rem    remaining part of the picture. This is the only method that leaves no
rem    trace at all, but it changes the resolution.
:build_crop
set /a KEEP_R=FX
set /a KEEP_L=VW-FX-FW
set /a KEEP_B=FY
set /a KEEP_T=VH-FY-FH
if !KEEP_R! geq !KEEP_L! (set "NW=!KEEP_R!" & set /a OX=0) else (set "NW=!KEEP_L!" & set /a OX=FX+FW)
if !KEEP_B! geq !KEEP_T! (set "NH=!KEEP_B!" & set /a OY=0) else (set "NH=!KEEP_T!" & set /a OY=FY+FH)
rem yuv420p needs even dimensions, so shave one pixel off when odd.
set /a MOD=NW %% 2
if !MOD! neq 0 set /a NW-=1
set /a MOD=NH %% 2
if !MOD! neq 0 set /a NH-=1
if !NW! leq 16 ( echo !RR![error] crop would destroy the picture: only !NW! px of width left.!R0! & exit /b 4 )
if !NH! leq 16 ( echo !RR![error] crop would destroy the picture: only !NH! px of height left.!R0! & exit /b 4 )
set "VF=crop=!NW!:!NH!:!OX!:!OY!"
call :say "!RC![crop] new resolution !NW! x !NH!  offset !OX!,!OY!  (source was !VW! x !VH!)!R0!"
exit /b 0

rem -- make_preview : write a before/after PNG pair ---------------------------
:make_preview
set "PDIR="
set "PSTEM="
for %%f in ("!DST!") do set "PDIR=%%~dpf"
for %%f in ("!DST!") do set "PSTEM=%%~nf"
set "TS="
for /f "delims=" %%t in ('powershell -NoProfile -Command "Get-Date -Format HHmmss" 2^>nul') do if not defined TS set "TS=%%t"
if not defined TS set "TS=%RANDOM%"
set "PF1=!PDIR!!PSTEM!_before_!TS!.png"
set "PF2=!PDIR!!PSTEM!_after_!TS!.png"
call :say "!RC![preview] writing one frame before and one after the fix...!R0!"
"!FFMPEG!" -hide_banner -v error -ss 1 -i "!SRC!" -frames:v 1 -update 1 "!PF1!" >nul 2>&1
if not exist "!PF1!" "!FFMPEG!" -hide_banner -v error -i "!SRC!" -frames:v 1 -update 1 "!PF1!" >nul 2>&1
"!FFMPEG!" -hide_banner -v error -ss 1 -i "!DST!" -frames:v 1 -update 1 "!PF2!" >nul 2>&1
if not exist "!PF2!" "!FFMPEG!" -hide_banner -v error -i "!DST!" -frames:v 1 -update 1 "!PF2!" >nul 2>&1
if exist "!PF1!" echo !RD!     before:!R0! !PF1!
if exist "!PF2!" echo !RD!     after :!R0! !PF2!
echo !RD!     Open both images and zoom into the rectangle to judge the result.!R0!
exit /b 0

rem -- need_num <value> <name> : must be a non-negative integer --------------
:need_num
set "NV=%~1"
set "NN=%~2"
if not defined NV (
  echo !RR![error] !NN! requires a number.!R0!
  exit /b 4
)
for /f "usebackq delims=0123456789" %%c in ('!NV!') do if not "%%c"=="" (
  echo !RR![error] !NN! must be a whole number, got: !NV!!R0!
  exit /b 4
)
exit /b 0

rem -- fsize <path> <outvar> : human readable, 64-bit safe --------------------
:fsize
set "FB="
for %%f in (%1) do set "FB=%%~zf"
if not defined FB (
  set "%~2=unknown"
  exit /b 0
)
set "TMP=!FB!"
set /a LEN=0
:fz_len
if not defined TMP goto fz_unit
set "TMP=!TMP:~1!"
set /a LEN+=1
goto fz_len
:fz_unit
set "DIV=1"
set "UNIT=B"
if !LEN! gtr 3 (set "DIV=1KB" & set "UNIT=KB")
if !LEN! gtr 6 (set "DIV=1MB" & set "UNIT=MB")
if !LEN! gtr 9 (set "DIV=1GB" & set "UNIT=GB")
set "RES="
for /f "delims=" %%s in ('powershell -NoProfile -Command "[math]::Round([int64]!FB!/!DIV!,2)" 2^>nul') do if not defined RES set "RES=%%s"
if defined RES (
  set "%~2=!RES! !UNIT! (!FB! bytes)"
) else (
  set "%~2=!FB! bytes"
)
exit /b 0

rem -- stamp <outvar> : seconds since midnight --------------------------------
:stamp
set "TT=%TIME: =0%"
set /a _hh=1%TT:~0,2% %% 100, _mm=1%TT:~3,2% %% 100, _ss=1%TT:~6,2% %% 100
set /a "%~1=_hh*3600+_mm*60+_ss"
exit /b 0

rem -- say <text> : print unless /quiet --------------------------------------
:say
if "!QUIET!"=="1" exit /b 0
echo(%~1
exit /b 0

:show_version
echo !TOOL! v!VER!  -  video-watermark-kit  (MIT)
exit /b 0

rem ============================================================================
rem  Help screen
rem ============================================================================
:usage
echo.
echo !RC!!TOOL! v!VER! - remove a fixed-position watermark from a video!R0!
echo.
echo !RG!USAGE!R0!
echo   !TOOL! "input.mp4" X Y W H ["output.mp4"] [switches]
echo   !TOOL! "F:\videos" X Y W H [switches]        a folder means batch mode
echo.
echo !RG!POSITIONAL ARGUMENTS!R0!
echo   input     Video file, or a folder to process recursively
echo   X  Y      Top-left pixel of the watermark rectangle
echo   W  H      Width and height of that rectangle, in pixels
echo   output    Optional. Default: "input_delogo.mp4" beside the source.
echo             Ignored in batch mode, where each file gets its own output.
echo.
echo !RG!FINDING X Y W H!R0!
echo   1.  ffmpeg -i "input.mp4" -frames:v 1 frame.png
echo   2.  Open frame.png in Paint, hover the top-left and the bottom-right of
echo       the watermark, then read the pixel coordinates from the status bar.
echo   3.  W = rightX - leftX    H = bottomY - topY
echo   4.  Pass those raw numbers. The /margin=4 default widens the box for you
echo       and the result is validated against the real frame size.
echo.
echo !RG!SWITCHES!R0!
echo   Value switches accept  /key=value  and  /key value  interchangeably.
echo.
echo   /method=delogo ^| crop ^| blur ^| cover        default: delogo
echo        delogo   edge-pixel interpolation, keeps full resolution (best)
echo        crop     cuts the whole band away - cleanest look, changes size
echo        blur     boxblur over the region - conceals rather than removes
echo        cover    solid black box - last resort
echo   /margin=N      pixels to grow the box on each side (default 4, 0 off)
echo   /start=S /end=E  filter only between S and E seconds, for a watermark
echo                      that appears late or only during part of the clip
echo   /crf=N         quality, 17-23 typical, lower is better (default 18)
echo   /preset=NAME   x264 effort ultrafast..veryslow (default slow)
echo   /codec=NAME    libx264 (default), libx265, h264_nvenc, libsvtav1
echo   /out=PATH      same as the 6th positional argument
echo   /preview       also write a before/after PNG pair to check the result
echo   /dry-run       print the exact FFmpeg command and stop
echo   /log=FILE      save the FFmpeg transcript, useful for bug reports
echo   /batch=FOLDER  explicit batch root instead of the positional input
echo   /y             allow replacing an existing output file
echo   /quiet         hide the informational lines
echo   /?  /help      this screen       /v or /version   print the version
echo.
echo !RG!EXAMPLES!R0!
echo   :: 1280x720 clip with a 91x47 bug near the bottom-right corner
echo   !TOOL! "my.mp4" 1139 651 91 47
echo.
echo   :: explicit output, faster encode, keep a log
echo   !TOOL! "my.mp4" 1139 651 91 47 "D:\out\clean.mp4" /preset=fast /log=run.log
echo.
echo   :: the mark only shows during the first 12 seconds
echo   !TOOL! "my.mp4" 20 20 160 60 /start=0 /end=12
echo.
echo   :: no interpolation patch wanted - cut the band off instead
echo   !TOOL! "my.mp4" 1139 651 91 47 /method=crop
echo.
echo   :: see exactly what would run, change nothing
echo   !TOOL! "my.mp4" 1139 651 91 47 /dry-run
echo.
echo   :: a whole export folder, H.265, with verification frames
echo   !TOOL! "D:\exports" 1139 651 91 47 /codec=libx265 /preview
echo.
echo !RG!EXIT CODES!R0!
echo   0 ok    1 usage    2 no ffmpeg    3 no input    4 bad params
echo   5 ffmpeg error     6 cannot write output
echo.
echo !RG!NOTES!R0!
echo   * The source file is never modified. FFmpeg runs with -n, so an existing
echo     output aborts instead of being silently replaced. Use /y to allow it.
echo   * Audio is stream-copied. If a container rejects the copy, re-encode the
echo     audio yourself with -c:a aac -b:a 192k.
echo   * delogo is mathematical interpolation, not AI inpainting. Over sharp
echo     lines or busy texture a soft patch stays visible. That is a limit of
echo     the method, shared by every non-AI tool.
echo   * Only process videos you own or are licensed to edit. Removing a
echo     watermark from someone else's work and redistributing it can be
echo     copyright infringement.
echo.
exit /b 1
