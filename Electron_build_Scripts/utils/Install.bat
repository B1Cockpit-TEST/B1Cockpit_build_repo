@echo off
setlocal enabledelayedexpansion

REM ===================================================================
REM PACKAGE INTEGRITY CHECK (SHA-256)
REM Verifies every extracted file against checksums.sha256, which is
REM generated at build time and packed into the installer.
REM
REM [CHECKSUM DISABLED] Temporarily switched off: the build no longer packs
REM Verify-Checksums.ps1 / checksums.sha256 into the installer.
REM To re-enable: un-comment every "[CHECKSUM DISABLED]" line below
REM (together with the build scripts, see createBuild.bat step 10).
REM ===================================================================
REM [CHECKSUM DISABLED] echo [INFO] Verifying package integrity...
REM [CHECKSUM DISABLED] IF NOT EXIST "%~dp0Verify-Checksums.ps1" (
REM [CHECKSUM DISABLED]     echo [ERROR] Verify-Checksums.ps1 not found next to Install.bat.
REM [CHECKSUM DISABLED]     GOTO INTEGRITY_FAILED
REM [CHECKSUM DISABLED] )
REM [CHECKSUM DISABLED] powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Verify-Checksums.ps1" -ManifestPath "%~dp0checksums.sha256"
REM [CHECKSUM DISABLED] IF %ERRORLEVEL% NEQ 0 GOTO INTEGRITY_FAILED
REM [CHECKSUM DISABLED] echo.
REM [CHECKSUM DISABLED] GOTO INTEGRITY_OK
REM [CHECKSUM DISABLED]
REM [CHECKSUM DISABLED] :INTEGRITY_FAILED
REM [CHECKSUM DISABLED] echo.
REM [CHECKSUM DISABLED] echo [ERROR] Package integrity check FAILED. Installation aborted.
REM [CHECKSUM DISABLED] echo [ERROR] The installer is corrupted or its files were modified.
REM [CHECKSUM DISABLED] echo [ERROR] Download the installer again, verify it against the published
REM [CHECKSUM DISABLED] echo [ERROR] .sha256 checksum, extract it to an empty folder and re-run Install.bat.
REM [CHECKSUM DISABLED] pause
REM [CHECKSUM DISABLED] exit /b 1

:INTEGRITY_OK

SET BASE_PATH=%cd%
SET DEFAULT_PORT=3000
SET DEFAULT_SERVICE_NAME=ENT_B1_Cockpit-win32-x64-UI_API

REM Create the config directory if it doesn't exist
@REM mkdir Config 2>nul
@REM if not exist "%BASE_PATH%\Config\config_flow.json" (
@REM     copy "%BASE_PATH%\ENT_B1_Cockpit-win32-x64\config_flow-template.json" "%BASE_PATH%\Config\config_flow.json"
@REM )

REM Read current values from config_flow.json
rem FOR /F "tokens=*" %%i IN ('powershell -NoProfile -Command "(Get-Content \"%BASE_PATH%\Config\config_flow.json\" | ConvertFrom-Json).'node-red-service-name'"') DO SET CURRENT_SERVICE_NAME=%%i
rem FOR /F "tokens=*" %%i IN ('powershell -NoProfile -Command "(Get-Content \"%BASE_PATH%\Config\config_flow.json\" | ConvertFrom-Json).port"') DO SET CURRENT_PORT=%%i
REM === Copy entire folder ===
REM Check if the target Config folder exists
SET SOURCE_CONFIG_DIR=%BASE_PATH%\ENT_B1_Cockpit-win32-x64\Config
SET TARGET_CONFIG_DIR=%BASE_PATH%\Config

SET "NSS_TARGET_DIR=%BASE_PATH%\ENT_B1_Cockpit-win32-x64"

IF NOT EXIST "%NSS_TARGET_DIR%\nssm.exe" (
    IF EXIST "%SOURCE_CONFIG_DIR%\nssm.exe" (
        copy "%SOURCE_CONFIG_DIR%\nssm.exe" "%NSS_TARGET_DIR%\nssm.exe" >NUL
        IF ERRORLEVEL 1 (
            echo ERROR: Failed to copy nssm.exe.
        ) ELSE (
            echo SUCCESS: nssm.exe copied successfully.
        )
    ) ELSE (
        echo ERROR: Source nssm.exe not found.
    )
) ELSE (
    echo INFO: nssm.exe already exists in target. Skipping copy.
)

if not exist "%TARGET_CONFIG_DIR%" (
    echo [INFO] Target Config folder not found. Creating...
    xcopy "%SOURCE_CONFIG_DIR%" "%TARGET_CONFIG_DIR%" /E /I /Y >nul
    echo [INFO] Config folder created successfully.
) else (
    echo [INFO] Config folder already exists. Checking individual files...
    for %%F in ("%SOURCE_CONFIG_DIR%\*") do (
        set "SRC_FILE=%%~fF"
        set "DEST_FILE=%TARGET_CONFIG_DIR%\%%~nxF"

        if not exist "!DEST_FILE!" (
            echo [INFO] File "%%~nxF" missing, fetching...
            copy /Y "!SRC_FILE!" "!DEST_FILE!" >nul
            echo [INFO] Fetched missing file: %%~nxF
        ) else (
            echo [WARN] File "%%~nxF" already exists.
            choice /C YN /M "Do you want to overwrite %%~nxF?"
            if errorlevel 2 (
                REM echo [WARN] You chose not to overwrite %%~nxF.
                echo [WARN] Skipping this file may cause unexpected issues.
                echo [WARN] Proceeding without overwriting is solely your responsibility.
                choice /C YN /M "Do you still want to skip overwriting %%~nxF?"
                if errorlevel 2 (
                    echo [INFO] Overwriting %%~nxF anyway for consistency...
                    copy /Y "!SRC_FILE!" "!DEST_FILE!" >nul
                    echo [INFO] Overwritten file: %%~nxF
                ) else (
                    echo [INFO] Proceeding without overwriting %%~nxF...
                )
            ) else (
                echo [INFO] Overwriting %%~nxF...
                copy /Y "!SRC_FILE!" "!DEST_FILE!" >nul
                echo [INFO] Overwritten file: %%~nxF
            )
        )
    )
)



FOR /F "tokens=*" %%i IN ('powershell -NoProfile -Command "$config = Get-Content \"%BASE_PATH%\Config\config_flow.json\" | ConvertFrom-Json; if ($config.PSObject.Properties.Name -contains \"node-red-service-name\") { $config.\"node-red-service-name\" } else { \"\" }"') DO SET CURRENT_SERVICE_NAME=%%i

FOR /F "tokens=*" %%i IN ('powershell -NoProfile -Command "$config = Get-Content \"%BASE_PATH%\Config\config_flow.json\" | ConvertFrom-Json; if ($config.PSObject.Properties.Name -contains \"port\") { $config.port } else { \"\" }"') DO SET CURRENT_PORT=%%i


REM Handle null or empty current service name
IF "%CURRENT_SERVICE_NAME%"=="" (
    SET CURRENT_SERVICE_NAME_VALID=0
) ELSE IF /I "%CURRENT_SERVICE_NAME%"=="null" (
    SET CURRENT_SERVICE_NAME_VALID=0
) ELSE IF "%CURRENT_SERVICE_NAME%"=="%DEFAULT_SERVICE_NAME%" (
    SET CURRENT_SERVICE_NAME_VALID=0
) ELSE (
    SET CURRENT_SERVICE_NAME_VALID=1
)

REM Handle null or empty current port
IF "%CURRENT_PORT%"=="" (
    SET CURRENT_PORT_VALID=0
) ELSE IF /I "%CURRENT_PORT%"=="null" (
    SET CURRENT_PORT_VALID=0
) ELSE IF "%CURRENT_PORT%"=="%DEFAULT_PORT%" (
	SET CURRENT_PORT_VALID=0
)ELSE (
    SET CURRENT_PORT_VALID=1
)

:CHOOSE_SERVICE_NAME
echo.
echo Choose an option for service name:
echo 	D - Use default: %DEFAULT_SERVICE_NAME%
SET SERVICE_CHOICE_TEXT=D

IF %CURRENT_SERVICE_NAME_VALID%==1 (
    echo 	L - Use last configured: %CURRENT_SERVICE_NAME%
    SET SERVICE_CHOICE_TEXT=!SERVICE_CHOICE_TEXT!/L
)
echo 	N - Enter a new service name
SET SERVICE_CHOICE_TEXT=!SERVICE_CHOICE_TEXT!/N

set /P SERVICE_CHOICE="Enter your choice (!SERVICE_CHOICE_TEXT!): "


IF /I "%SERVICE_CHOICE%"=="D" (
    SET NODE_RED_SERVICE_NAME=%DEFAULT_SERVICE_NAME%
) ELSE IF /I "%SERVICE_CHOICE%"=="L" (
    IF %CURRENT_SERVICE_NAME_VALID%==1 (
        SET NODE_RED_SERVICE_NAME=%CURRENT_SERVICE_NAME%
    ) ELSE (
        echo.
        echo No valid last configured service name found.
        goto CHOOSE_SERVICE_NAME
    )
) ELSE IF /I "%SERVICE_CHOICE%"=="N" (
    SET /P NODE_RED_SERVICE_NAME="Enter new service name: "
) ELSE (
    echo.
    echo Invalid choice. Please try again.
    goto CHOOSE_SERVICE_NAME
)

REM Check if service name already exists
powershell -NoProfile -Command "if (Get-Service -Name '%NODE_RED_SERVICE_NAME%' -ErrorAction SilentlyContinue) { exit 1 }"
IF %ERRORLEVEL% NEQ 0 (
    echo.
    echo A service with the same name already exists. Please enter a unique name.
    goto CHOOSE_SERVICE_NAME
)

:CHOOSE_PORT
echo.
echo Choose an option for port:
echo 	D - Use default: %DEFAULT_PORT%
SET PORT_CHOICE_TEXT=D

IF %CURRENT_PORT_VALID%==1 (
    echo 	L - Use last configured: %CURRENT_PORT%
    SET PORT_CHOICE_TEXT=!PORT_CHOICE_TEXT!/L
)
echo 	N - Enter a new port
SET PORT_CHOICE_TEXT=!PORT_CHOICE_TEXT!/N

set /P PORT_CHOICE="Enter your choice (!PORT_CHOICE_TEXT!): "


IF /I "%PORT_CHOICE%"=="D" (
    SET NODE_RED_PORT=%DEFAULT_PORT%
) ELSE IF /I "%PORT_CHOICE%"=="L" (
    IF %CURRENT_PORT_VALID%==1 (
        SET NODE_RED_PORT=%CURRENT_PORT%
    ) ELSE (
        echo.
        echo No valid last configured port found.
        goto CHOOSE_PORT
    )
) ELSE IF /I "%PORT_CHOICE%"=="N" (
    SET /P NODE_RED_PORT="Enter new port: "
) ELSE (
    echo.
    echo Invalid choice. Please try again.
    goto CHOOSE_PORT
)

REM Check if port is in use
powershell -NoProfile -Command "if (Get-NetTCPConnection -LocalPort %NODE_RED_PORT% -ErrorAction SilentlyContinue) { exit 1 }"
IF %ERRORLEVEL% NEQ 0 (
    echo.
    echo The provided port is already in use. Please choose a different port.
    goto CHOOSE_PORT
)

SET NODE_RED_SERVICE_DESCRIPTION=Entitec-%NODE_RED_SERVICE_NAME%-PORT-%NODE_RED_PORT%
SET NSSM_DIR=%BASE_PATH%\ENT_B1_Cockpit-win32-x64
SET NODE_RED_DIR=%BASE_PATH%\ENT_B1_Cockpit-win32-x64

REM Update config_flow.json with new values
rem powershell -NoProfile -Command "$config = Get-Content '%BASE_PATH%\Config\config_flow.json' | ConvertFrom-Json; $config.'node-red-service-name' = '%NODE_RED_SERVICE_NAME%'; $config.port = %NODE_RED_PORT%; $config | ConvertTo-Json -Depth 5 | Set-Content '%BASE_PATH%\Config\config_flow.json'"
powershell -NoProfile -Command "$config = Get-Content '%BASE_PATH%\Config\config_flow.json' | ConvertFrom-Json; if (-not ($config.PSObject.Properties.Name -contains 'node-red-service-name')) { $config | Add-Member -NotePropertyName 'node-red-service-name' -NotePropertyValue '' }; if (-not ($config.PSObject.Properties.Name -contains 'port')) { $config | Add-Member -NotePropertyName 'port' -NotePropertyValue 0 }; $config.'node-red-service-name' = '%NODE_RED_SERVICE_NAME%'; $config.port = %NODE_RED_PORT%; $config | ConvertTo-Json -Depth 5 | Set-Content '%BASE_PATH%\Config\config_flow.json'"


SET NODE_RED_SERVICE_LOG=%NODE_RED_DIR%\node_red_service_console.txt
SET NODE_RED_LAUNCHER=%NODE_RED_DIR%\ENT_B1_Cockpit.exe

"%NSSM_DIR%\nssm" install "%NODE_RED_SERVICE_NAME%" "%NODE_RED_LAUNCHER%"
"%NSSM_DIR%\nssm" set "%NODE_RED_SERVICE_NAME%" AppDirectory "%NODE_RED_DIR%"
"%NSSM_DIR%\nssm" set "%NODE_RED_SERVICE_NAME%" AppParameters " > \"%NODE_RED_SERVICE_LOG%\""
"%NSSM_DIR%\nssm" set "%NODE_RED_SERVICE_NAME%" Description "%NODE_RED_SERVICE_DESCRIPTION%"

timeout /t 5 /nobreak >nul
"%NSSM_DIR%\nssm" start "%NODE_RED_SERVICE_NAME%"

endlocal
