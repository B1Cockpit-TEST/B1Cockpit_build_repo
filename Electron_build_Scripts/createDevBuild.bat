@echo off
setlocal enabledelayedexpansion

REM ===================================================================
REM DEV BUILD - same as createBuild.bat, but the build version is
REM passed in instead of being read from ENT_B1_Cockpit\version.json.
REM
REM Usage:  createDevBuild.bat [version]
REM   Version source (first one found wins):
REM     1. first argument           e.g. createDevBuild.bat 1.4.0-dev.2
REM     2. BUILD_VERSION env var    (set by the dev-build GitHub workflow)
REM     3. version.json in UI5_PATH (same behaviour as createBuild.bat)
REM   Format: MAJOR.MINOR.PATCH[.BUILD][-prerelease]
REM     e.g. 1.4.0 / 1.4.0-dev.2 / 2026.12.01.0623 (a "v" or project-name
REM     prefix is dropped). See utils\Resolve-BuildVersion.ps1.
REM ===================================================================
set "VERSION_ARG=%~1"


REM ===================================================================
REM LOAD CONFIGURATION
REM ===================================================================
echo [STEP 0] Loading configuration from 0_0_Config.env...
for /f "usebackq tokens=1,* delims==" %%A in ("%~dp00_0_Config.env") do (
    set %%A=%%B
)
echo [INFO] Configuration loaded.
echo [DEBUG] PROJECT=%PROJECT%
echo [DEBUG] UI5_PATH=%UI5_PATH%
echo [DEBUG] API_PATH=%API_PATH%
echo.

REM ===================================================================
REM SET PATHS
REM ===================================================================
cd /d "%~dp0"
cd ..
set "BASE_DIR=%cd%"
set "BUILD_DIR=%BASE_DIR%\%Build_Dir%"
set "ELECTRON_SCRIPT_PATH=%~dp0"

REM Safety guard: abort if config failed to load (Build_Dir would be empty)
if "%Build_Dir%"=="" (
    echo [ERROR] Build_Dir is empty - config file failed to load. Aborting to prevent data loss.
    exit /b 1
)

echo [INFO] Base Directory: %BASE_DIR%
echo [INFO] Build Directory: %BUILD_DIR%
echo.

REM ===================================================================
REM RESOLVE BUILD VERSION (argument > BUILD_VERSION > version.json)
REM ===================================================================
REM BUILD_VERSION_RAW is read by Resolve-BuildVersion.ps1 from the environment,
REM so the raw (possibly messy) input never lands on a cmd command line.
set "BUILD_VERSION_RAW="
set "VERSION_SOURCE="
if defined VERSION_ARG (
    set "BUILD_VERSION_RAW=%VERSION_ARG%"
    set "VERSION_SOURCE=command-line argument"
) else if defined BUILD_VERSION (
    set "BUILD_VERSION_RAW=%BUILD_VERSION%"
    set "VERSION_SOURCE=BUILD_VERSION environment variable"
) else (
    for /f "delims=" %%v in ('powershell -NoProfile -Command "(Get-Content -Raw -Path '%UI5_PATH%\version.json' | ConvertFrom-Json).version"') do set "BUILD_VERSION_RAW=%%v"
    set "VERSION_SOURCE=%UI5_PATH%\version.json"
)

if not defined BUILD_VERSION_RAW (
    echo [ERROR] No build version given and none found in version.json.
    if not defined CI pause
    exit /b 1
)

REM VERSION     = cleaned version (UI, version.json, installer name, release tag)
REM PKG_VERSION = strict semver for package.json - npm rejects anything else
REM               e.g. 2026.12.01.0623 -> 2026.12.1-623
set "VERSION="
set "PKG_VERSION="
for /f "tokens=1,2" %%a in ('powershell -NoProfile -ExecutionPolicy Bypass -File "%ELECTRON_SCRIPT_PATH%utils\Resolve-BuildVersion.ps1"') do (
    set "VERSION=%%a"
    set "PKG_VERSION=%%b"
)
if not defined PKG_VERSION (
    echo [ERROR] Invalid build version from %VERSION_SOURCE% - see message above.
    if not defined CI pause
    exit /b 1
)
echo [INFO] Build version: %VERSION%  (from %VERSION_SOURCE%)
echo [INFO] npm version:   %PKG_VERSION%
echo.

REM ===================================================================
REM SCRIPT 1: CLEAN BUILD DIRECTORY
REM ===================================================================
echo [STEP 1] Cleaning build directory...
if not exist "%BUILD_DIR%" (
    echo [WARN] Build directory "%BUILD_DIR%" not found. Skipping clean.
    goto :step2
)
cd /d "%BUILD_DIR%"
echo [INFO] Cleaning everything in build directory "%BUILD_DIR%"...
for /D %%D in (*) do (
    echo [INFO] Deleting folder: %%D
    rmdir /s /q "%%D" 2>nul
)
for %%F in (*) do (
    echo [INFO] Deleting file: %%F
    del /q "%%F" 2>nul
)
echo [INFO] Build directory cleaned.
echo.

:step2
REM ===================================================================
REM SCRIPT 2: CREATE BUILD STRUCTURE & COPY FILES
REM ===================================================================
echo [STEP 2] Creating build structure...

echo [INFO] UI5 Path: %UI5_PATH%
echo [INFO] API Path: %API_PATH%
echo [INFO] Build Directory: %BUILD_DIR%

if not exist "%BUILD_DIR%" mkdir "%BUILD_DIR%"
if not exist "%BUILD_DIR%\API" mkdir "%BUILD_DIR%\API"

echo [INFO] Copying flow.json...
echo [DEBUG] UI5_PATH=%UI5_PATH%

set "FLOW_JSON_PATH=%UI5_PATH%\flow.json"

echo [DEBUG] FLOW_JSON_PATH=!FLOW_JSON_PATH!

if exist "!FLOW_JSON_PATH!" (
    echo [DEBUG] flow.json found
    copy /y "!FLOW_JSON_PATH!" "%BUILD_DIR%\flow.json" >nul
) else (
    echo [DEBUG] flow.json NOT found
    dir "%UI5_PATH%"
    exit /b 1
)

REM Only the custom nodes referenced as "file:API/ENT_RED_CustomNodes/..." in
REM package-template.json are copied - unused nodes are left out of the EXE.
echo [INFO] Copying used ENT_RED_CustomNodes to build\API...
powershell -NoProfile -ExecutionPolicy Bypass -File "%ELECTRON_SCRIPT_PATH%utils\Copy-CustomNodes.ps1" -PackageJson "%ELECTRON_SCRIPT_PATH%electron_files\package-template.json" -Source "%API_PATH%\ENT_RED_CustomNodes" -Destination "%BUILD_DIR%\API\ENT_RED_CustomNodes"
if %errorlevel% neq 0 (
    echo [ERROR] Copying custom nodes failed.
    if not defined CI pause
    exit /b 1
)
echo [INFO] Build structure created.
echo.

REM ===================================================================
REM SCRIPT 3: COPY ELECTRON FILES & GENERATE MAIN.JS
REM ===================================================================
echo [STEP 3] Preparing Electron files...

echo [INFO] PROJECT: %PROJECT%
echo [INFO] APPLICATION_PORT: %APPLICATION_PORT%

if not exist "%BUILD_DIR%" mkdir "%BUILD_DIR%"
copy /Y "%ELECTRON_SCRIPT_PATH%electron_files\preload.js" "%BUILD_DIR%\" >nul
copy /y "%ELECTRON_SCRIPT_PATH%electron_files\nssm.exe" "%BUILD_DIR%\" >nul

echo [INFO] Preparing main.js...
cd /d "%BUILD_DIR%"
if exist "%ELECTRON_SCRIPT_PATH%electron_files\main_b1Cockpit_template.js" (
    copy /Y "%ELECTRON_SCRIPT_PATH%electron_files\main_b1Cockpit_template.js" "main-template.js" >nul
    copy /Y "%ELECTRON_SCRIPT_PATH%electron_files\package-template.json" "package.json" >nul
) else (
    echo [ERROR] main_b1cockpit.js not found. Exiting...
    if not defined CI pause
    exit /b 1
)

xcopy /E /I /Y "%ELECTRON_SCRIPT_PATH%utils\yo-pilot.utils" "%BUILD_DIR%\API\ENT_RED_CustomNodes\yo-pilot\yo-pilot.utils" >nul
CALL powershell -Command "(gc 'main-template.js') | Out-File -encoding ASCII 'main.js'"
del main-template.js >nul
echo [INFO] Electron files prepared.
echo.

REM ===================================================================
REM SCRIPT 4: NPM INSTALL IN BUILD DIRECTORY
REM ===================================================================
echo [STEP 4] Running npm install in build directory...
cd /d "%BUILD_DIR%"
echo [INFO] Current directory: %cd%
call npm install
if %errorlevel% neq 0 (
    echo [ERROR] npm install failed.
    if not defined CI pause
    exit /b %errorlevel%
)
echo [INFO] npm install completed.
echo.

REM ===================================================================
REM SCRIPT 5: ELECTRON PACKAGER - CREATE EXE
REM ===================================================================
echo [STEP 5] Creating Electron EXE...
cd /d "%BUILD_DIR%"
echo [INFO] Current directory: %cd%

set "productName=%PROJECT%"
set "appVersion=1.0.0"

echo [INFO] Using build version: !VERSION!  (package.json: !PKG_VERSION!)

CALL powershell -Command "((Get-Content 'package.json') -replace '@version', '!PKG_VERSION!') | Set-Content -Encoding ASCII 'package.json'"

echo [INFO] Running electron-packager for product: %productName%
call npx electron-packager . "%productName%" --overwrite --asar --platform=win32 --arch=x64 --prune=true --out=release-builds --win32metadata.CompanyName='Entitec' --win32metadata.ProductName="%productName%" --version-string.CompanyName='Entitec' --version-string.FileDescription='B1_Cockpit' --version-string.FileVersion="!VERSION!" --version-string.ProductVersion="!VERSION!" --version-string.ProductName="%productName%"

if %errorlevel% neq 0 (
    echo [ERROR] EXE packaging failed with error code: %errorlevel%
    if not defined CI pause
    exit /b %errorlevel%
)
echo [INFO] EXE created successfully.
echo [INFO] Continuing to next step...
echo.

REM ===================================================================
REM SCRIPT 6: SETUP TEMP FOLDER FOR UI BUILD
REM ===================================================================
echo [STEP 6] Setting up temp folder for UI build...
cd /d "%BASE_DIR%"
if exist temp rmdir /s /q temp
mkdir temp

echo [INFO] Copying webapp folder...
xcopy /s /e /y "%UI5_PATH%\webapp\*" "temp\webapp\" >nul
if exist "%BASE_DIR%\target\package.json" (
    copy /Y "%BASE_DIR%\target\package.json" "temp\package.json" >nul
) else (
    copy /Y "%ELECTRON_SCRIPT_PATH%utils\package.json" "temp\package.json" >nul
)

if exist "%BASE_DIR%\target\ui5.yaml" (
    copy /Y "%BASE_DIR%\target\ui5.yaml" "temp\ui5.yaml" >nul
) else (
    copy /Y "%ELECTRON_SCRIPT_PATH%utils\ui5.yaml" "temp\ui5.yaml" >nul
)

if exist "%BASE_DIR%\target\moveToDist.js" (
    copy /Y "%BASE_DIR%\target\moveToDist.js" "temp\moveToDist.js" >nul
) else (
    copy /Y "%ELECTRON_SCRIPT_PATH%utils\moveToDist.js" "temp\moveToDist.js" >nul
)

cd temp
echo [INFO] Running npm install in temp directory...
call npm install
if %errorlevel% neq 0 (
    echo [ERROR] npm install failed.
    if not defined CI pause
    exit /b %errorlevel%
)
echo [INFO] Temp folder setup complete.
echo.

REM ===================================================================
REM SCRIPT 7: BUILD UI (NPM RUN BUILD)
REM ===================================================================
echo [STEP 7] Building UI...
cd /d "%BASE_DIR%\temp"
set "TEMP_PATH=%cd%"

SET BUILD_DATE=%date:~10,4%/%date:~4,2%/%date:~7,2% %time:~0,2%:%time:~3,2%
echo [INFO] Version: %VERSION%

SET FILE_WITH_VERSION=%TEMP_PATH%\webapp\view\Login.view.xml
SET FILE_WITH_VERSION2=%TEMP_PATH%\webapp\fragments\UserInfo.fragment.xml
CALL powershell -Command "(gc '%FILE_WITH_VERSION%') -replace 'Version 1.0.0', 'Version %VERSION%' | Out-File -encoding ASCII '%FILE_WITH_VERSION%'"
CALL powershell -Command "(gc '%FILE_WITH_VERSION%') -replace '2021/03/31', '%BUILD_DATE%' | Out-File -encoding ASCII '%FILE_WITH_VERSION%'"
CALL powershell -Command "(gc '%FILE_WITH_VERSION2%') -replace 'Version 1.0.0', 'Version %VERSION%' | Out-File -encoding ASCII '%FILE_WITH_VERSION2%'"
CALL powershell -Command "(gc '%FILE_WITH_VERSION2%') -replace '2021/03/31', '%BUILD_DATE%' | Out-File -encoding ASCII '%FILE_WITH_VERSION2%'"

echo [INFO] Running npm run build...
call npm run build
IF %ERRORLEVEL% NEQ 0 (
    echo [ERROR] npm run build failed. Aborting.
    if not defined CI pause
    exit /b %ERRORLEVEL%
)
echo [INFO] UI build complete.
echo.

REM ===================================================================
REM SCRIPT 8: COPY BUILT FILES & CLEANUP TEMP
REM ===================================================================
echo [STEP 8] Copying built files to release...
set "RELEASE_DIR=%BUILD_DIR%\release-builds\%PROJECT%-win32-x64"

mkdir "%RELEASE_DIR%\projects\ENT_B1_Cockpit\webapp" 2>nul

set "SOURCE_PATH=%BASE_DIR%\temp\dist"
set "TARGET_PATH=%RELEASE_DIR%\projects\ENT_B1_Cockpit\webapp"

if exist "%SOURCE_PATH%" (
    echo [INFO] Copying from "%SOURCE_PATH%" to "%TARGET_PATH%"...
    xcopy "%SOURCE_PATH%\*" "%TARGET_PATH%\" /E /I /Y
    echo [INFO] Files copied successfully.

    set "TEMP_FOLDER=%BASE_DIR%\temp"
    if exist "!TEMP_FOLDER!" (
        echo [INFO] Deleting temp folder...
        rmdir /S /Q "!TEMP_FOLDER!"
        echo [INFO] Temp folder deleted.
    )
) else (
    echo [ERROR] Source path "%SOURCE_PATH%" does not exist.
)

echo [INFO] Writing version.json with build version %VERSION%...
REM Copy of the source version.json (other fields kept) with "version" set to the build version.
powershell -NoProfile -Command "$src = '%UI5_PATH%\version.json'; if (Test-Path $src) { $c = Get-Content -Raw $src | ConvertFrom-Json } else { $c = New-Object PSObject }; $c | Add-Member -NotePropertyName version -NotePropertyValue '%VERSION%' -Force; $c | ConvertTo-Json -Depth 10 | Set-Content -Encoding ASCII '%RELEASE_DIR%\projects\ENT_B1_Cockpit\version.json'"
if %errorlevel% neq 0 (
    echo [ERROR] Writing version.json failed.
    if not defined CI pause
    exit /b 1
)
echo [INFO] Files copied and temp cleaned.
echo.

REM ===================================================================
REM SCRIPT 9: CREATE CONFIG FOLDER STRUCTURE
REM ===================================================================
echo [STEP 9] Creating configuration structure...
cd /d "%BUILD_DIR%\release-builds"

if not exist Config mkdir Config

(
    echo {
    echo     "description": "API ENVIRONMENT",
    echo     "b1-sl-config": {
    echo         "serviceLayerUrl": null,
    echo         "companyName": null,
    echo         "password": null,
    echo         "maxPageSize": null,
    echo         "logFilePath": null
    echo     },
    echo     "hana-db-connection": {
    echo         "server": null,
    echo         "port": null,
    echo         "database": null,
    echo         "userName": null,
    echo         "password": null,
    echo         "maxRecordSet": null,
    echo         "logFilePath": "",
    echo         "dedicated_config_override": true
    echo     }
    echo }
) > "Config\config_flow.json"

echo [INFO] Adding PORT configuration...
powershell -Command "$c = Get-Content 'Config\config_flow.json' -Raw | ConvertFrom-Json; $c | Add-Member -NotePropertyName port -NotePropertyValue '3000'; $c | ConvertTo-Json -Depth 10 | Set-Content 'Config\config_flow.json'"

mkdir "Config\log_flows" 2>nul

if exist "%BUILD_DIR%\nssm.exe" (
    echo [INFO] Copying nssm.exe...
    copy "%BUILD_DIR%\nssm.exe" "%PROJECT%-win32-x64\nssm.exe" >nul
    copy /Y "%BUILD_DIR%\nssm.exe" "Config\nssm.exe" >nul
)

echo [INFO] Copying ENT_B1_Scripts...
xcopy /s /e /y "%API_PATH%\ENT_B1_Scripts\*" "%PROJECT%-win32-x64\projects\ENT_B1_Scripts\" >nul
xcopy "%ELECTRON_SCRIPT_PATH%electron_files\bin" "%PROJECT%-win32-x64\bin" /E /I /Y >nul

echo [INFO] Copying Config folder to all release builds...
for /d %%D in (*-win32-x64) do (
    xcopy /E /I /Y "Config" "%%D\Config" >nul
)
echo [INFO] Configuration structure created.
echo.

REM ===================================================================
REM SCRIPT 10: CREATE INSTALLER WITH 7-ZIP
REM ===================================================================
echo [STEP 10] Creating installer...
cd /d "%ELECTRON_SCRIPT_PATH%utils\7-Zip"

echo [INFO] Version: %VERSION%

set "version=%VERSION%"
set "INSTALLER_FILE=%ELECTRON_SCRIPT_PATH%%PROJECT%-Installer-%version%.exe"
REM [CHECKSUM DISABLED] set "PAYLOAD_MANIFEST=%BUILD_DIR%\release-builds\checksums.sha256"

REM ===================================================================
REM [CHECKSUM DISABLED] SHA-256 checksums are temporarily switched off.
REM To re-enable: un-comment every "[CHECKSUM DISABLED]" line in this
REM step (10a, 10b, 10d, summary) and switch back to the original 7z line.
REM ===================================================================

REM --- 10a: SHA-256 manifest of everything packed into the installer ---
REM     Install.bat verifies the extracted files against this manifest.
REM     Keep this file list identical to the 7z file list below.
REM [CHECKSUM DISABLED] echo [INFO] Generating payload checksum manifest...
REM [CHECKSUM DISABLED] powershell -NoProfile -ExecutionPolicy Bypass -File "%ELECTRON_SCRIPT_PATH%utils\New-Checksums.ps1" -OutFile "%PAYLOAD_MANIFEST%" "%BUILD_DIR%\release-builds\%PROJECT%-win32-x64" "%ELECTRON_SCRIPT_PATH%utils\Install.bat" "%ELECTRON_SCRIPT_PATH%utils\Uninstall.bat" "%ELECTRON_SCRIPT_PATH%utils\Auto_Restart_Cockpit.bat" "%ELECTRON_SCRIPT_PATH%utils\Reconfig.bat" "%ELECTRON_SCRIPT_PATH%utils\Verify-Checksums.ps1"
REM [CHECKSUM DISABLED] if %errorlevel% neq 0 (
REM [CHECKSUM DISABLED]     echo [ERROR] Payload checksum generation failed.
REM [CHECKSUM DISABLED]     if not defined CI pause
REM [CHECKSUM DISABLED]     exit /b 1
REM [CHECKSUM DISABLED] )

REM --- 10b: Build the SFX installer (remove any old one: "7z a" would append to it) ---
REM     Stale .sha256/.json files from earlier builds are still removed, so no
REM     outdated checksum file is left next to the new installer.
echo [INFO] Creating installer: %PROJECT%-Installer-%version%.exe
if exist "%INSTALLER_FILE%" del /f /q "%INSTALLER_FILE%"
if exist "%INSTALLER_FILE%.sha256" del /f /q "%INSTALLER_FILE%.sha256"
if exist "%ELECTRON_SCRIPT_PATH%%PROJECT%-Installer-%version%.json" del /f /q "%ELECTRON_SCRIPT_PATH%%PROJECT%-Installer-%version%.json"

REM [CHECKSUM DISABLED] Original 7z line (packs Verify-Checksums.ps1 + checksums.sha256):
REM [CHECKSUM DISABLED] 7z a -sfx "%INSTALLER_FILE%" "%BUILD_DIR%\release-builds\%PROJECT%-win32-x64" "%ELECTRON_SCRIPT_PATH%utils\Install.bat" "%ELECTRON_SCRIPT_PATH%utils\Uninstall.bat" "%ELECTRON_SCRIPT_PATH%utils\Auto_Restart_Cockpit.bat" "%ELECTRON_SCRIPT_PATH%utils\Reconfig.bat" "%ELECTRON_SCRIPT_PATH%utils\Verify-Checksums.ps1" "%PAYLOAD_MANIFEST%"
7z a -sfx "%INSTALLER_FILE%" "%BUILD_DIR%\release-builds\%PROJECT%-win32-x64" "%ELECTRON_SCRIPT_PATH%utils\Install.bat" "%ELECTRON_SCRIPT_PATH%utils\Uninstall.bat" "%ELECTRON_SCRIPT_PATH%utils\Auto_Restart_Cockpit.bat" "%ELECTRON_SCRIPT_PATH%utils\Reconfig.bat"
if %errorlevel% neq 0 (
    echo [ERROR] Installer creation failed.
    if not defined CI pause
    exit /b 1
)

REM --- 10c: Test archive integrity ---
7z t "%INSTALLER_FILE%" >nul
if %errorlevel% neq 0 (
    echo [ERROR] Installer archive test failed.
    if not defined CI pause
    exit /b 1
)

REM --- 10d: SHA-256 of the installer for download verification (.sha256 + .json) ---
REM [CHECKSUM DISABLED] echo [INFO] Generating installer checksum...
REM [CHECKSUM DISABLED] powershell -NoProfile -ExecutionPolicy Bypass -File "%ELECTRON_SCRIPT_PATH%utils\New-Checksums.ps1" -Installer "%INSTALLER_FILE%" -Product "%PROJECT%" -Version "%version%" -PayloadManifest "%PAYLOAD_MANIFEST%"
REM [CHECKSUM DISABLED] if %errorlevel% neq 0 (
REM [CHECKSUM DISABLED]     echo [ERROR] Installer checksum generation failed.
REM [CHECKSUM DISABLED]     if not defined CI pause
REM [CHECKSUM DISABLED]     exit /b 1
REM [CHECKSUM DISABLED] )
echo [INFO] Checksum generation is disabled - no .sha256 / .json files created.

cd /d "%ELECTRON_SCRIPT_PATH%"


REM ===================================================================
REM SCRIPT 11: Copy this installer file to B1cockpit build folder
REM ===================================================================
@REM xcopy /E /I /Y "%ELECTRON_SCRIPT_PATH%\%PROJECT%-Installer-%version%.exe" "D:\Projects_BUILD\B1CockPit\B1Cockpit_Builds" >nul

echo.
echo ========================================
echo [SUCCESS] DEV BUILD COMPLETE! (version %VERSION%)
echo ========================================
echo [INFO] Installer created: %PROJECT%-Installer-%version%.exe
REM [CHECKSUM DISABLED] echo [INFO] Checksum file:     %PROJECT%-Installer-%version%.exe.sha256
REM [CHECKSUM DISABLED] echo [INFO] Release manifest:  %PROJECT%-Installer-%version%.json
echo [INFO] Location: %ELECTRON_SCRIPT_PATH%
echo ========================================
if not defined CI pause
endlocal