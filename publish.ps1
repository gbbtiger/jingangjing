#Requires -Version 5.1
<#
.SYNOPSIS
    Upload this static site to GitHub and publish it with GitHub Pages.

.DESCRIPTION
    One command does everything:
      1. Checks Git and locates GitHub CLI (downloads the official portable gh if needed)
      2. Opens a browser for GitHub login on the first run
      3. Commits local changes on main
      4. Creates the GitHub repository if it does not exist
      5. Pushes main
      6. Enables GitHub Pages (unless -NoPages) and waits for the site URL

.PARAMETER RepoName
    GitHub repository name. Defaults to "jingangjing".

.PARAMETER Owner
    GitHub user or organization. Defaults to the signed-in user.

.PARAMETER Visibility
    Visibility used only when creating a new repository: public (default) or private.
    GitHub Pages on a private repository may require a paid GitHub plan.

.PARAMETER CommitMessage
    Commit message used when local changes are committed. Defaults to "Update site".

.PARAMETER NoPages
    Only push the code; do not enable or wait for GitHub Pages.

.PARAMETER DryRun
    Show what would happen without changing anything or logging in.

.EXAMPLE
    .\publish.ps1

.EXAMPLE
    .\publish.ps1 -RepoName jingangjing-site -Visibility private -NoPages
#>
[CmdletBinding()]
param(
    [string]$RepoName = 'jingangjing',
    [string]$Owner = '',
    [ValidateSet('public', 'private')]
    [string]$Visibility = 'public',
    [string]$CommitMessage = 'Update site',
    [switch]$NoPages,
    [switch]$DryRun
)

# Native tools (git/gh) write to stderr for normal "not found" situations.
# Keep non-terminating errors and check $LASTEXITCODE explicitly instead.
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
$PSNativeCommandUseErrorActionPreference = $false

function Write-Step {
    param([string]$Message)
    Write-Host "`n==> $Message" -ForegroundColor Cyan
}

function Stop-WithError {
    param([string]$Message)
    Write-Host "`nERROR: $Message" -ForegroundColor Red
    exit 1
}

function Get-CacheRoot {
    $base = $env:LOCALAPPDATA
    if (-not $base) { $base = $env:TEMP }
    return (Join-Path $base 'jingangjing-publish')
}

function Resolve-Gh {
    param([bool]$AllowDownload)

    if ($env:GH_EXE -and (Test-Path -LiteralPath $env:GH_EXE -PathType Leaf)) {
        return (Resolve-Path -LiteralPath $env:GH_EXE).Path
    }
    $command = Get-Command gh -ErrorAction SilentlyContinue
    if ($command -and $command.Source) { return $command.Source }

    $cacheRoot = Get-CacheRoot
    $cached = Join-Path $cacheRoot 'bin\gh.exe'
    if (Test-Path -LiteralPath $cached -PathType Leaf) { return $cached }
    if (-not $AllowDownload) { return $null }

    Write-Host 'GitHub CLI (gh) was not found. Downloading the official portable release...'
    $headers = @{
        'User-Agent' = 'jingangjing-publish'
        'Accept' = 'application/vnd.github+json'
    }
    $tempRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('jingangjing-gh-' + [guid]::NewGuid().ToString('N'))
    try {
        $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/cli/cli/releases/latest' -Headers $headers -TimeoutSec 60 -ErrorAction Stop
        $assets = @($release.assets | Where-Object { $_.name -match '^gh_.*_windows_amd64\.zip$' })
        if ($assets.Count -eq 0) { throw 'Could not find the Windows amd64 release of GitHub CLI.' }
        $asset = $assets[0]

        New-Item -ItemType Directory -Path $tempRoot -Force -ErrorAction Stop | Out-Null
        $zipPath = Join-Path $tempRoot $asset.name
        Write-Host ('Downloading {0} ({1:N1} MB) ...' -f $asset.name, ($asset.size / 1MB))
        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zipPath -UseBasicParsing -TimeoutSec 900 -ErrorAction Stop
        $extractDir = Join-Path $tempRoot 'extract'
        Expand-Archive -LiteralPath $zipPath -DestinationPath $extractDir -Force -ErrorAction Stop
        $exe = Get-ChildItem -LiteralPath $extractDir -Recurse -Filter 'gh.exe' -File -ErrorAction Stop | Select-Object -First 1
        if (-not $exe) { throw 'gh.exe was not found in the downloaded archive.' }

        $binDir = Join-Path $cacheRoot 'bin'
        New-Item -ItemType Directory -Path $binDir -Force -ErrorAction Stop | Out-Null
        $target = Join-Path $binDir 'gh.exe'
        Copy-Item -LiteralPath $exe.FullName -Destination $target -Force -ErrorAction Stop
        Write-Host 'GitHub CLI downloaded.'
        return $target
    }
    catch {
        throw "Could not download GitHub CLI: $($_.Exception.Message)"
    }
    finally {
        if (Test-Path -LiteralPath $tempRoot) {
            Remove-Item -LiteralPath $tempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

function Test-SameGitHubRepo {
    param(
        [string]$Url,
        [string]$Owner,
        [string]$Repo
    )
    if (-not $Url) { return $false }
    $slug = [regex]::Escape($Owner) + '/' + [regex]::Escape($Repo)
    $patterns = @(
        "^https://github\.com/$slug(?:\.git)?/?$",
        "^git@github\.com:$slug(?:\.git)?$",
        "^ssh://git@github\.com/$slug(?:\.git)?/?$"
    )
    foreach ($pattern in $patterns) {
        if ($Url.Trim() -imatch $pattern) { return $true }
    }
    return $false
}

Set-Location -LiteralPath $PSScriptRoot

Write-Host '=============================================' -ForegroundColor DarkCyan
Write-Host '  Jingangjing -> GitHub Pages publisher' -ForegroundColor DarkCyan
Write-Host '=============================================' -ForegroundColor DarkCyan

$gitCommand = Get-Command git -ErrorAction SilentlyContinue
if (-not $gitCommand) {
    Stop-WithError 'Git is not installed or not on PATH. Install it from https://git-scm.com/download/win and run this script again.'
}
if ($RepoName -notmatch '^[A-Za-z0-9._-]+$') {
    Stop-WithError "Invalid repository name '$RepoName'."
}
if ($Owner -and $Owner -notmatch '^[A-Za-z0-9](?:[A-Za-z0-9-]*[A-Za-z0-9])?$') {
    Stop-WithError "Invalid GitHub owner '$Owner'."
}

$gh = Resolve-Gh -AllowDownload:(-not $DryRun)

if ($DryRun) {
    Write-Step 'Dry run (nothing will be changed)'
    Write-Host "Project directory : $PSScriptRoot"
    if ($gh) {
        Write-Host "GitHub CLI        : $gh"
    }
    else {
        Write-Host 'GitHub CLI        : missing (the script would download it)'
    }
    if (Test-Path -LiteralPath '.git') {
        $dryBranch = (& git symbolic-ref --short HEAD 2>$null | Out-String).Trim()
        if (-not $dryBranch) { $dryBranch = '(unknown)' }
        Write-Host "Current branch    : $dryBranch"
        $dryOrigin = (& git remote get-url origin 2>$null | Out-String).Trim()
        if ($dryOrigin) {
            Write-Host "origin            : $dryOrigin"
        }
        else {
            Write-Host 'origin            : (none)'
        }
    }
    else {
        Write-Host 'Local git repo    : missing (the script would run git init)'
    }
    if ($Owner) {
        Write-Host "Target repository : https://github.com/$Owner/$RepoName"
    }
    else {
        Write-Host "Target repository : https://github.com/<signed-in-user>/$RepoName"
    }
    Write-Host "Visibility        : $Visibility (used only when creating a new repository)"
    if ($NoPages) {
        Write-Host 'GitHub Pages      : skipped (-NoPages)'
    }
    else {
        Write-Host 'GitHub Pages      : enabled from the main branch, root folder'
    }
    Write-Host 'Dry run complete. Nothing was changed.'
    exit 0
}

if (-not $gh) { Stop-WithError 'Could not locate GitHub CLI.' }

# 1. GitHub login
Write-Step 'Checking GitHub login'
& $gh auth status --hostname github.com *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host 'No GitHub login found. A browser will open; sign in and authorize GitHub CLI.'
    & $gh auth login --hostname github.com --git-protocol https --web --skip-ssh-key
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'GitHub login was not completed.' }
}
& $gh auth status --hostname github.com *> $null
if ($LASTEXITCODE -ne 0) { Stop-WithError 'GitHub login was not completed.' }

& $gh auth setup-git --hostname github.com *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host 'Warning: could not configure git to use GitHub CLI credentials; the push will use the existing Git credential helper.' -ForegroundColor Yellow
}

$login = (& $gh api user --jq '.login' 2>$null | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or -not $login) {
    Stop-WithError 'Could not read the signed-in GitHub username.'
}
if (-not $Owner) { $Owner = $login }
Write-Host "Signed in as $login. Target: $Owner/$RepoName"

# 2. Local repository, identity and commit
Write-Step 'Preparing the local git repository'
if (-not (Test-Path -LiteralPath '.git')) {
    & git init -b main *> $null
    if ($LASTEXITCODE -ne 0) {
        & git init *> $null
        if ($LASTEXITCODE -ne 0) { Stop-WithError 'git init failed.' }
    }
}

$branch = (& git symbolic-ref --short HEAD 2>$null | Out-String).Trim()
if (-not $branch) { Stop-WithError 'Could not determine the current git branch.' }
if ($branch -ne 'main') {
    Write-Host "Renaming local branch '$branch' to 'main'."
    & git branch -M main
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not rename the local branch to main.' }
}

$gitUserName = (& git config user.name 2>$null | Out-String).Trim()
if (-not $gitUserName) {
    & git config user.name $login
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not set git user.name.' }
    Write-Host "Set git user.name to $login for this repository."
}
$gitUserEmail = (& git config user.email 2>$null | Out-String).Trim()
if (-not $gitUserEmail) {
    $userId = (& $gh api user --jq '.id' 2>$null | Out-String).Trim()
    if (-not $userId) { $userId = $login }
    $noreplyEmail = "$userId+$login@users.noreply.github.com"
    & git config user.email $noreplyEmail
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not set git user.email.' }
    Write-Host "Set git user.email to $noreplyEmail for this repository."
}

& git add -A
if ($LASTEXITCODE -ne 0) { Stop-WithError 'git add failed.' }
& git diff --cached --quiet
$hasStagedChanges = ($LASTEXITCODE -eq 1)
if ($LASTEXITCODE -gt 1) { Stop-WithError 'git diff failed.' }
if ($hasStagedChanges) {
    & git commit -m $CommitMessage
    if ($LASTEXITCODE -ne 0) { Stop-WithError 'git commit failed.' }
    Write-Host 'Committed local changes.'
}
else {
    Write-Host 'No new local changes to commit.'
}

& git rev-parse --verify HEAD *> $null
if ($LASTEXITCODE -ne 0) { Stop-WithError 'There is nothing to publish: the repository has no commits.' }

# 3. Remote repository and push
Write-Step "Checking GitHub repository $Owner/$RepoName"
$repoJson = (& $gh repo view "$Owner/$RepoName" --json nameWithOwner,viewerPermission,isPrivate 2>$null | Out-String).Trim()
$repoExists = ($LASTEXITCODE -eq 0 -and $repoJson)
$repoInfo = $null
if ($repoExists) {
    try { $repoInfo = $repoJson | ConvertFrom-Json -ErrorAction Stop } catch { $repoInfo = $null }
    if ($repoInfo -and $repoInfo.viewerPermission -and (@('ADMIN', 'MAINTAIN', 'WRITE') -notcontains $repoInfo.viewerPermission)) {
        Stop-WithError "You do not have write access to $Owner/$RepoName."
    }
    Write-Host 'Repository already exists; it will be updated.'
}
else {
    Write-Host 'Repository not found; it will be created.'
}

$originUrl = (& git remote get-url origin 2>$null | Out-String).Trim()
if ($LASTEXITCODE -ne 0) { $originUrl = '' }
if ($originUrl -and -not (Test-SameGitHubRepo -Url $originUrl -Owner $Owner -Repo $RepoName)) {
    Stop-WithError "The existing git remote 'origin' points to '$originUrl', not to $Owner/$RepoName. Use -Owner/-RepoName to match it, or remove the wrong remote, then run this script again."
}

$repoUrl = "https://github.com/$Owner/$RepoName"
if (-not $repoExists) {
    Write-Step "Creating $Visibility repository $Owner/$RepoName"
    $visibilityFlag = "--$Visibility"
    if ($originUrl) {
        & $gh repo create "$Owner/$RepoName" $visibilityFlag --description 'Jingangjing - Diamond Sutra reader'
        if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not create the GitHub repository.' }
    }
    else {
        & $gh repo create "$Owner/$RepoName" $visibilityFlag --source . --remote origin --push --description 'Jingangjing - Diamond Sutra reader'
        if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not create or push the GitHub repository.' }
    }
}

if ($repoExists -or $originUrl) {
    if (-not $originUrl) {
        & git remote add origin "$repoUrl.git"
        if ($LASTEXITCODE -ne 0) { Stop-WithError 'Could not add the origin remote.' }
    }
    Write-Step 'Pushing main to GitHub'
    & git push -u origin main
    if ($LASTEXITCODE -ne 0) {
        Stop-WithError 'git push failed. If the remote repository already has commits, resolve the history manually and run this script again.'
    }
}

Write-Host "Repository: $repoUrl" -ForegroundColor Green

# 4. GitHub Pages
if ($NoPages) {
    Write-Host 'GitHub Pages was skipped (-NoPages).'
    Write-Host 'Done.'
    exit 0
}

Write-Step 'Enabling GitHub Pages'
$pagesEndpoint = "repos/$Owner/$RepoName/pages"
$pagesJson = (& $gh api $pagesEndpoint 2>$null | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or -not $pagesJson) {
    $body = '{"source":{"branch":"main","path":"/"}}'
    $body | & $gh api --method POST $pagesEndpoint --input - | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Stop-WithError 'Could not enable GitHub Pages. For a private repository, GitHub Pages may require a paid plan. You can also enable it manually under Settings > Pages.'
    }
    Write-Host 'GitHub Pages enabled (source: main branch, root folder).'
}
else {
    Write-Host 'GitHub Pages is already enabled.'
}

$siteUrl = ''
$deadline = (Get-Date).AddMinutes(6)
while ((Get-Date) -lt $deadline) {
    $pollJson = (& $gh api $pagesEndpoint 2>$null | Out-String).Trim()
    if ($LASTEXITCODE -eq 0 -and $pollJson) {
        try { $pages = $pollJson | ConvertFrom-Json -ErrorAction Stop } catch { $pages = $null }
        if ($pages) {
            if ($pages.html_url) { $siteUrl = [string]$pages.html_url }
            $status = [string]$pages.status
            if ($status -eq 'errored') {
                Stop-WithError 'GitHub Pages reported a build error. Open the repository Settings > Pages for details.'
            }
            if ($status -eq 'built' -and $siteUrl) { break }
        }
    }
    Start-Sleep -Seconds 10
}

if (-not $siteUrl) {
    $siteUrl = "https://$Owner.github.io/$RepoName/"
}
Write-Host "Website: $siteUrl" -ForegroundColor Green

Write-Step 'Waiting for the website to respond'
$siteReady = $false
$deadline = (Get-Date).AddMinutes(4)
while ((Get-Date) -lt $deadline) {
    try {
        $response = Invoke-WebRequest -Uri $siteUrl -UseBasicParsing -Method Head -TimeoutSec 15 -ErrorAction Stop
        if ($response.StatusCode -ge 200 -and $response.StatusCode -lt 400) {
            $siteReady = $true
            break
        }
    }
    catch {
    }
    Start-Sleep -Seconds 10
}

if ($siteReady) {
    Write-Host 'Website is live and responding.' -ForegroundColor Green
}
else {
    Write-Host 'The push and Pages setup succeeded, but the first build is still running. The URL above will become available shortly.' -ForegroundColor Yellow
}

Write-Host "`nDone. Repository: $repoUrl"
exit 0
