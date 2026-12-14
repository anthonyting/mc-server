$script:EssentialsXJenkinsRoot = "https://ci.ender.zone/job/EssentialsX"

function Update-EssentialsX {
    param (
        $versionGroup
    )

    Write-Host "Getting the latest EssentialsX snapshot build info from CI..."
    $coreFileName = "EssentialsX.jar"
    $chatFileName = "EssentialsXChat.jar"

    $apiUrl = "$script:EssentialsXJenkinsRoot/lastSuccessfulBuild/api/json"
    $buildInfo = Invoke-UpdateHttpRequest -Request {
        Invoke-RestMethod -Uri $apiUrl -Headers (Get-UpdateRequestHeaders) -ErrorAction Stop
    }

    $coreArtifact = $buildInfo.artifacts |
        Where-Object { $_.fileName -match '^EssentialsX-[0-9].*\.jar$' -and $_.fileName -notmatch 'Chat' } |
        Select-Object -First 1
    $chatArtifact = $buildInfo.artifacts |
        Where-Object { $_.fileName -match '^EssentialsXChat-[0-9].*\.jar$' } |
        Select-Object -First 1

    if ($null -eq $coreArtifact -or $null -eq $chatArtifact) {
        throw "Could not resolve EssentialsX Core and Chat JAR artifacts from CI."
    }

    $buildVersion = [string]$buildInfo.id
    if ([string]::IsNullOrWhiteSpace($buildVersion)) {
        $buildVersion = [string]$buildInfo.number
    }
    if ($coreArtifact.fileName -match '^EssentialsX-(.+)\.jar$') {
        $releaseVersion = $Matches[1]
    }
    else {
        $releaseVersion = $buildVersion
    }

    $essentialsPath = Get-PluginInstallPath -FileName $coreFileName
    $essentialsChatPath = Get-PluginInstallPath -FileName $chatFileName
    $essentialsComponents = @{
        EssentialsX = $releaseVersion
        EssentialsXChat = $releaseVersion
    }

    if (Test-ServerUpdateInstalled `
            -Components $essentialsComponents `
            -Paths @($essentialsPath, $essentialsChatPath)) {
        Write-Host "EssentialsX $releaseVersion is already installed; skipping downloads."
        return
    }

    $stagingDirectory = New-UpdateStagingDirectory -Name "essentialsx"
    try {
        $coreDownloadPath = Join-Path $stagingDirectory $coreArtifact.fileName
        $chatDownloadPath = Join-Path $stagingDirectory $chatArtifact.fileName
        $coreDownloadUrl = "$script:EssentialsXJenkinsRoot/lastSuccessfulBuild/artifact/$($coreArtifact.relativePath)"
        $chatDownloadUrl = "$script:EssentialsXJenkinsRoot/lastSuccessfulBuild/artifact/$($chatArtifact.relativePath)"

        foreach ($url in @($coreDownloadUrl, $chatDownloadUrl)) {
            $null = Get-ValidatedUpdateDownloadUri `
                -Uri $url `
                -ExpectedHost "ci.ender.zone" `
                -ArtifactName "EssentialsX artifact"
        }

        Write-Host "Downloading and verifying $($coreArtifact.fileName)..."
        Invoke-UpdateDownload `
            -Uri $coreDownloadUrl `
            -ExpectedHost "ci.ender.zone" `
            -ArtifactName $coreArtifact.fileName `
            -OutFile $coreDownloadPath

        Write-Host "Downloading and verifying $($chatArtifact.fileName)..."
        Invoke-UpdateDownload `
            -Uri $chatDownloadUrl `
            -ExpectedHost "ci.ender.zone" `
            -ArtifactName $chatArtifact.fileName `
            -OutFile $chatDownloadPath

        $verifiedDownloads = @(
            @{ Path = $coreDownloadPath; Target = $essentialsPath },
            @{ Path = $chatDownloadPath; Target = $essentialsChatPath }
        )

        Install-UpdateArtifacts -Artifacts $verifiedDownloads
        Set-ServerUpdateVersions -Components $essentialsComponents
        Write-Host "Installed verified EssentialsX snapshot $releaseVersion."
    }
    finally {
        Remove-UpdateStagingDirectory -Path $stagingDirectory
    }
}
