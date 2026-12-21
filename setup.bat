@echo off
setlocal

rem ===== Practice folder setup (ASCII only) =====
set "ROOT=C:\handson\bat\work"

rem --- Safety 1: run only from C:\handson\bat\ ---
if /i not "%~dp0"=="C:\handson\bat\" (
  echo [STOP] Put this file in C:\handson\bat\ and run it again.
  pause
  exit /b 1
)

rem --- Safety 2: never overwrite an existing work folder ---
if exist "%ROOT%" (
  echo [STOP] %ROOT% already exists. Nothing was changed.
  pause
  exit /b 1
)

mkdir "%ROOT%\data"
mkdir "%ROOT%\logs"
mkdir "%ROOT%\sub\deep"
mkdir "%ROOT%\backup"

rem --- txt ---
> "%ROOT%\data\a.txt" echo hello a
> "%ROOT%\data\b.txt" echo hello b
> "%ROOT%\data\memo 2026.txt" echo file name has a space
> "%ROOT%\sub\note.txt" echo note in sub
> "%ROOT%\sub\deep\deep.txt" echo note in deep

rem --- csv ---
> "%ROOT%\data\sales.csv" (
  echo id,item,price
  echo 1,apple,100
  echo 2,banana,80
  echo 3,orange,120
)

rem --- log ---
> "%ROOT%\logs\app_20261201.log" (
  echo 2026-12-01 09:00:00 INFO start
  echo 2026-12-01 09:05:00 INFO end
)
> "%ROOT%\logs\app_20261210.log" (
  echo 2026-12-10 09:00:00 INFO start
  echo 2026-12-10 09:03:00 ERROR file not found
  echo 2026-12-10 09:05:00 INFO end
)
> "%ROOT%\logs\app_20261213.log" (
  echo 2026-12-13 09:00:00 INFO start
)

echo.
echo [DONE] Created files:
dir /s /b "%ROOT%"
pause
