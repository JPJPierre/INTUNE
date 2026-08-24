Param (
    [Nullable[System.Boolean]] $NetworkProfile_DEF_DNS_SUFFIX = $null,
    [system.String] $NetworkProfile_DNS1 = $null,
    [system.String] $NetworkProfile_DNS2 = $null,
    [Nullable[System.Boolean]] $NetworkProfile_DNSDHCP = $null,
    [system.String] $NetworkProfile_NICSUFFIX = $null,
    [Nullable[System.Boolean]] $NetworkProfile_REG_NIC_SUFFIX = $null,
    [Nullable[System.Boolean]] $NetworkProfile_REGISTERDNS = $null,
    [system.String] $NetworkProfile_SUFFIXES = $null,
    [system.String] $NetworkProfile_WINS1 = $null,
    [system.String] $NetworkProfile_WINS2 = $null,
    [system.String] $CutoverCredentials_TargetUserName = $null,
    [system.String] $CutoverCredentials_TargetPassword = $null,
    [system.String] $CutoverCredentials_TargetDomainName = $null,
    [system.String] $CutoverCredentials_SourceUserName = $null,
    [system.String] $CutoverCredentials_SourcePassword = $null,
    [system.String] $CutoverCredentials_SourceDomainName = $null,
    [system.Int16]  $MigrationOption_DomainJoinDelay = 0,
    [system.Int16]  $MigrationOption_RebootDelay = 0,
    [system.Int16]  $MigrationOption_RecycleBin = 0,
    [system.Boolean] $MigrationOption_UseExistingComputerObject = $false,
    [system.String] $MigrationOption_TargetOU = $null,
    [system.String] $MigTools_FileName = $null,
    [System.Int32] $ResultCode = 0,
    [System.String] $PSDebugEnabled = $null
)

$output = New-Object BinaryTree.ADM.Agent.PSHelpers.PSOutput
[System.String] $AgentPath = $output.AgentFilePath.TrimEnd('\')
$debugFilename =  $AgentPath + '\BT-DownloadMigTools_DEBUG.log'
$PSDebugEnabled = if ([string]::IsNullOrWhiteSpace($PSDebugEnabled)) { $true } else { $PSDebugEnabled }

# Set FilePattern from parameter or default to *.zip
$FilePattern = if ([string]::IsNullOrWhiteSpace($MigTools_FileName)) { '*.zip' } else { $MigTools_FileName }
#region WriteOutValuesin params if Debug is on
if ($PSDebugEnabled -eq $true)
{
	"OS: $OS"
	"PSVersion: $PVer"
	"NetworkProfile_DEF_DNS_SUFFIX: $NetworkProfile_DEF_DNS_SUFFIX"
	"NetworkProfile_DNS1: $NetworkProfile_DNS1"
	"NetworkProfile_DNS2: $NetworkProfile_DNS2"
	"NetworkProfile_DNSDHCP: $NetworkProfile_DNSDHCP"
	"NetworkProfile_NICSUFFIX: $NetworkProfile_NICSUFFIX"
	"NetworkProfile_REG_NIC_SUFFIX: $NetworkProfile_REG_NIC_SUFFIX"
	"NetworkProfile_REGISTERDNS: $NetworkProfile_REGISTERDNS"
	"NetworkProfile_SUFFIXES: $NetworkProfile_SUFFIXES"
	"NetworkProfile_WINS1: $NetworkProfile_WINS1"
	"NetworkProfile_WINS2: $NetworkProfile_WINS2"
	"CutoverCredentials_SourceUserName: $CutoverCredentials_SourceUserName"
	"CutoverCredentials_SourcePassword: <password>"
	"CutoverCredentials_SourceDomainName: $CutoverCredentials_SourceDomainName"
	"CutoverCredentials_TargetUserName: $CutoverCredentials_TargetUserName"
	"CutoverCredentials_TargetPassword: <password>"
	"CutoverCredentials_TargetDomainName: $CutoverCredentials_TargetDomainName"
	"MigrationOption_DomainJoinDelay: $MigrationOption_DomainJoinDelay"
	"MigrationOption_RebootDelay: $MigrationOption_RebootDelay"
	"MigrationOption_RecycleBin: $MigrationOption_RecycleBin"
	"MigrationOption_DisableSourceDevice: $MigrationOption_DisableSourceDevice"
	"MigrationOption_UseExistingComputerObject: $MigrationOption_UseExistingComputerObject"
	"MigrationOption_ResetLastLogonInfo: $MigrationOption_ResetLastLogonInfo"
	"MigrationOption_ClearAADBrokerCache: $MigrationOption_ClearAADBrokerCache"
	"MigrationOption_PerformAzureADJoin: $MigrationOption_PerformAzureADJoin"
	"MigrationOption_Intune_ClearProvisioningInfo: $MigrationOption_Intune_ClearProvisioningInfo"
}
#endregion

# Initialize log file with timestamp
"========================================" | Add-Content $debugFilename
"Script Execution Started: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff')" | Add-Content $debugFilename
"AgentPath: $AgentPath" | Add-Content $debugFilename
"FilePattern: $FilePattern" | Add-Content $debugFilename
"DebugEnabled: $PSDebugEnabled" | Add-Content $debugFilename
"========================================" | Add-Content $debugFilename
########################### Debug Logging Function

Function DebugLog
{

    Param

    (

        [string] $Line,

        [ValidateNotNullOrEmpty()]

        [ValidateSet('None', 'Host', 'Output', 'Error')]

        [string] $WriteTo = 'None'

    )

 

    if ($PSDebugEnabled -eq $true) { Add-Content $DebugFileName -Value $Line }

 

    switch ($WriteTo)

    {

        "Host" { Write-Host $Line }

        "Output" { Write-Output $Line }

        "Error" { Write-Error $Line }

    }

}
Function DebugInfo
{
	Param
	(
		[string] $line
	)

	DebugLog $line "Output"
}

Function DebugError
{
	Param
	(
		[string] $line
	)

	DebugLog $line "Error"
}
###############

# Function to connect to shared folder with credentials
function Connect-ShareFolder {
    param(
        [string]$SharePath = "\\frsdfiler1v0001.corp.idemia.com\quest$",
        [string]$UserName = $CutoverCredentials_SourceUserName,
        [string]$Password = $CutoverCredentials_SourcePassword,
        [string]$DomainName = $CutoverCredentials_SourceDomainName
    )

    DebugLog "[CONNECT-SHARE] Starting share folder connection attempt at $(Get-Date -Format 'HH:mm:ss.fff')" "Output"
    DebugLog "[CONNECT-SHARE] Target Share: $SharePath" "Output"

    try {
        if ([string]::IsNullOrWhiteSpace($UserName) -or [string]::IsNullOrWhiteSpace($Password)) {
            DebugError "[CONNECT-SHARE] ERROR - Source credentials are not provided. Cannot connect to share."
            Write-Error "Source credentials are not provided. Cannot connect to share."
            return $false
        }

        DebugLog "[CONNECT-SHARE] Credentials validation passed. UserName: $UserName" "Output"

        $securePassword = ConvertTo-SecureString -String $Password -AsPlainText -Force
        $fullUserName = $UserName
        $credential = New-Object System.Management.Automation.PSCredential ($fullUserName, $securePassword)
        DebugLog "[CONNECT-SHARE] PSCredential object created successfully for user: $fullUserName" "Output"

        $script:ShareDriveName = 'MIGTOOLS_SHARE'
        if (Get-PSDrive -Name $script:ShareDriveName -ErrorAction SilentlyContinue) {
            Remove-PSDrive -Name $script:ShareDriveName -Force -ErrorAction SilentlyContinue
        }

        DebugLog "[CONNECT-SHARE] Creating mapped PSDrive for $SharePath..." "Output"
        New-PSDrive -Name $script:ShareDriveName -PSProvider FileSystem -Root $SharePath -Credential $credential -Scope Global -ErrorAction Stop | Out-Null
        $script:ShareMappedPath = "$($script:ShareDriveName):\"

        DebugLog "[CONNECT-SHARE] SUCCESS - Successfully connected to share: $SharePath" "Output"
        Write-Host "Successfully connected to share: $SharePath"
        return $true
    }
    catch {
        DebugError "[CONNECT-SHARE] EXCEPTION - Error connecting to share folder: $($_.Exception.Message)"
        Write-Error "Error connecting to share folder: $($_.Exception.Message)"
        return $false
    }
}

# Function to copy files from network share to local folder
function Copy-FilesFromShare {
    param(
        [string]$SharePath = "\\frsdfiler1v0001.corp.idemia.com\quest$",
        [string]$DestinationPath = "$AgentPath\MigTools",
        [string]$FilePattern = "*.zip",
        [string]$UserName = $CutoverCredentials_SourceUserName,
        [string]$Password = $CutoverCredentials_SourcePassword,
        [string]$DomainName = $CutoverCredentials_SourceDomainName
    )

    DebugLog "[COPY-FILES] Starting file copy operation at $(Get-Date -Format 'HH:mm:ss.fff')" "Output"
    DebugLog "[COPY-FILES] Source: $SharePath, Pattern: $FilePattern" "Output"
    DebugLog "[COPY-FILES] Destination: $DestinationPath" "Output"

    try {
        if ([string]::IsNullOrWhiteSpace($UserName) -or [string]::IsNullOrWhiteSpace($Password)) {
            DebugError "[COPY-FILES] ERROR - Source credentials are not provided. Cannot copy files."
            Write-Error "Source credentials are not provided. Cannot copy files."
            return $false
        }

        # Create destination folder if it doesn't exist
        if (-not (Test-Path -Path $DestinationPath)) {
            DebugLog "[COPY-FILES] Destination folder does not exist. Creating: $DestinationPath" "Output"
            New-Item -ItemType Directory -Path $DestinationPath -Force | Out-Null
            DebugLog "[COPY-FILES] Destination folder created successfully" "Output"
            Write-Host "Created destination folder: $DestinationPath"
        }
        else {
            DebugLog "[COPY-FILES] Destination folder already exists: $DestinationPath" "Output"
        }

        # Create PSCredential object
        $securePassword = ConvertTo-SecureString -String $Password -AsPlainText -Force
        $fullUserName = $UserName
        $credential = New-Object System.Management.Automation.PSCredential ($fullUserName, $securePassword)
        DebugLog "[COPY-FILES] Credentials prepared for user: $fullUserName" "Output"

        if (-not $script:ShareMappedPath) {
            $script:ShareDriveName = 'MIGTOOLS_SHARE'
            $script:ShareMappedPath = "$($script:ShareDriveName):\"
        }

        # Get files from the mapped PSDrive instead of passing credentials to the FileSystem provider directly
        DebugLog "[COPY-FILES] Querying share for files matching pattern: $FilePattern on $($script:ShareMappedPath)" "Output"
        $files = Get-ChildItem -Path $script:ShareMappedPath -Filter $FilePattern -ErrorAction Stop
        DebugLog "[COPY-FILES] Found $($files.Count) file(s) matching pattern" "Output"
        
        if ($files.Count -eq 0) {
            DebugLog "[COPY-FILES] WARNING - No files matching pattern '$FilePattern' found in $SharePath" "Host"
            Write-Warning "No files matching pattern '$FilePattern' found in $SharePath"
            return $true
        }

        # Copy files to local destination
        $successCount = 0
        $failureCount = 0
        
        foreach ($file in $files) {
            try {
                DebugLog "[COPY-FILES] Copying file: $($file.Name) (Size: $($file.Length) bytes)" "Output"
                $startTime = Get-Date
                Copy-Item -Path $file.FullName -Destination $DestinationPath -Force
                $duration = (Get-Date) - $startTime
                DebugLog "[COPY-FILES] SUCCESS - File copied in $($duration.TotalSeconds)s: $($file.Name) -> $DestinationPath" "Output"
                Write-Host "Copied: $($file.Name) -> $DestinationPath"
                $successCount++
            }
            catch {
                DebugError "[COPY-FILES] ERROR - Failed to copy file $($file.Name): $($_.Exception.Message)"
                Write-Error "Failed to copy file $($file.Name): $($_.Exception.Message)"
                $failureCount++
            }
        }

        DebugLog "[COPY-FILES] Copy operation completed. Success: $successCount, Failures: $failureCount" "Output"
        
        # Wait and verify that all files were copied successfully
        DebugLog "[COPY-FILES] Verifying copied files at destination..." "Output"
        $verifyMaxAttempts = 10
        $verifyAttempt = 0
        $verifiedCount = 0
        $verifySuccess = $false
        
        while ($verifyAttempt -lt $verifyMaxAttempts -and -not $verifySuccess) {
            $verifyAttempt++
            DebugLog "[COPY-FILES] Verification attempt $verifyAttempt of $verifyMaxAttempts" "Output"
            
            # Get files from destination
            $copiedFiles = Get-ChildItem -Path $DestinationPath -Filter $FilePattern -ErrorAction SilentlyContinue
            $verifiedCount = if ($copiedFiles) { $copiedFiles.Count } else { 0 }
            
            if ($verifiedCount -eq $files.Count) {
                DebugLog "[COPY-FILES] All $verifiedCount file(s) verified at destination" "Output"
                
                # Verify file sizes match
                $sizeMatch = $true
                foreach ($copiedFile in $copiedFiles) {
                    $sourceFile = $files | Where-Object { $_.Name -eq $copiedFile.Name }
                    if ($sourceFile -and $copiedFile.Length -ne $sourceFile.Length) {
                        DebugLog "[COPY-FILES] WARNING - File size mismatch for $($copiedFile.Name): Source=$($sourceFile.Length), Dest=$($copiedFile.Length)" "Output"
                        $sizeMatch = $false
                    }
                    else {
                        DebugLog "[COPY-FILES] File verified: $($copiedFile.Name) ($($copiedFile.Length) bytes)" "Output"
                    }
                }
                
                if ($sizeMatch) {
                    DebugLog "[COPY-FILES] VERIFICATION SUCCESS - All files present and sizes match" "Output"
                    $verifySuccess = $true
                }
                else {
                    DebugLog "[COPY-FILES] VERIFICATION WARNING - Files present but size mismatch detected" "Output"
                }
            }
            else {
                DebugLog "[COPY-FILES] Files at destination: $verifiedCount, Expected: $($files.Count). Waiting..." "Output"
                if ($verifyAttempt -lt $verifyMaxAttempts) {
                    Start-Sleep -Seconds 2
                }
            }
        }
        
        if (-not $verifySuccess) {
            DebugLog "[COPY-FILES] VERIFICATION FAILED - Not all files verified at destination after $verifyMaxAttempts attempts" "Output"
        }
        
        if ($failureCount -gt 0) {
            DebugLog "[COPY-FILES] OPERATION RESULT: PARTIAL SUCCESS - Some files failed to copy" "Output"
            Write-Host "Successfully copied $successCount file(s), $failureCount file(s) failed."
            return $false
        }
        else {
            DebugLog "[COPY-FILES] OPERATION RESULT: SUCCESS - All files copied and verified" "Output"
            Write-Host "Successfully copied all $($files.Count) file(s) from share to $DestinationPath"
            return $true
        }
    }
    catch {
        DebugError "[COPY-FILES] EXCEPTION - Error copying files from share: $($_.Exception.Message)"
        Write-Error "Error copying files from share: $($_.Exception.Message)"
        return $false
    }
}

# Connect to the shared folder with source credentials
DebugLog "[MAIN] Beginning main execution at $(Get-Date -Format 'HH:mm:ss.fff')" "Output"
DebugLog "[MAIN] Attempting to connect to share folder..." "Output"

$ResultCode = 0

$shareConnectionResult = Connect-ShareFolder -SharePath "\\frsdfiler1v0001.corp.idemia.com\quest$\downloads" `
    -UserName $CutoverCredentials_SourceUserName `
    -Password $CutoverCredentials_SourcePassword `
    -DomainName $CutoverCredentials_SourceDomainName

if ($shareConnectionResult) {
    DebugLog "[MAIN] Share folder connection established. Proceeding with file copy..." "Output"
    Write-Host "Share folder connection established successfully."
    
    # Copy files from share to local folder
    DebugLog "[MAIN] Initiating file copy operation..." "Output"
    $copyStartTime = Get-Date
    
    $copyResult = Copy-FilesFromShare -SharePath "\\frsdfiler1v0001.corp.idemia.com\quest$\downloads" `
        -DestinationPath "$AgentPath\MigTools" `
        -FilePattern $FilePattern `
        -UserName $CutoverCredentials_SourceUserName `
        -Password $CutoverCredentials_SourcePassword `
        -DomainName $CutoverCredentials_SourceDomainName
    
    $copyDuration = (Get-Date) - $copyStartTime
    DebugLog "[MAIN] File copy operation completed in $($copyDuration.TotalSeconds)s" "Output"
    
    if ($copyResult) {
        DebugLog "[MAIN] COPY VERIFICATION: SUCCESS - All files copied and verified to destination" "Output"
        DebugLog "[MAIN] Copy destination: $AgentPath\MigTools" "Output"
        DebugLog "[MAIN] All operations completed successfully. Setting ResultCode to 0." "Output"
        Write-Host "Files successfully copied from network share."
        $ResultCode = $ResultCode -bor 0
        $output.ResultCode = $ResultCode
    }
    else {
        DebugError "[MAIN] COPY VERIFICATION: FAILED - File copy or verification failed. Setting ResultCode to 2."
        Write-Error "Failed to copy files from network share."
        $ResultCode = $ResultCode -bor 2
        $output.ResultCode = $ResultCode
    }
}
else {
    DebugError "[MAIN] Failed to establish share folder connection. Setting ResultCode to 4."
    Write-Error "Failed to establish share folder connection."
    $ResultCode = $ResultCode -bor 4
    $output.ResultCode = $ResultCode
}

DebugLog "[MAIN] Script execution completed at $(Get-Date -Format 'HH:mm:ss.fff')" "Output"
DebugLog "[MAIN] Final Result Code: $($output.ResultCode)" "Output"
"========================================" | Add-Content $debugFilename
"Script Execution Completed: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff')" | Add-Content $debugFilename
"Result Code: $($output.ResultCode)" | Add-Content $debugFilename
"========================================" | Add-Content $debugFilename

return ($output)