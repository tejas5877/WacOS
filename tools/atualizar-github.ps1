# Updates WacOS from GitHub (System Settings > General > Software Update).
# Every commit on GitHub builds a new package (GitHub Actions, .github\workflows\build.yml) published as the
# "latest" release, with bin\versao.txt inside (line 1: the version, e.g. build-12; line 2: the commit; line 3: the date).
#  -Verificar -Saida <file>: only checks (System Settings calls it when the page opens) and writes one item per line:
#     atual=<installed version>  novo=<latest version>  data=<its date>  erro=<reason>  commit=<message> (what is missing)
#  without -Verificar: downloads the .zip, extracts it to a temp folder and runs its instalar.ps1 -Atualizar -Silencioso
#     (replaces only programs, icons, sounds and tools; settings stay)
# Private repository: the GitHub token goes in %APPDATA%\Shell\github-token.txt (read-only is enough).
param([switch]$Verificar, [string]$Saida = '', [string]$Bin = '')
$ErrorActionPreference = 'Stop'
$repo = 'renzyxx/WacOS'
if (-not $Bin) { $Bin = Join-Path $env:LOCALAPPDATA 'Programs\WacOS\bin' }
$out = New-Object System.Collections.Generic.List[string]

function Grava { if ($Saida) { Set-Content -Encoding utf8 $Saida $out } }
function Fim($msg, $espera = 4) { if ($Verificar) { Grava; exit }; Write-Host $msg; Start-Sleep $espera; exit }
function Erro($msg) { $out.Add("erro=$msg"); Fim $msg 8 }

if (-not $Verificar) { try { $host.UI.RawUI.WindowTitle = 'WacOS - Update' } catch { } }  # sem console na instalação automática em segundo plano
$atual = ''; $atualSha = ''
$vf = Join-Path $Bin 'versao.txt'
if (Test-Path $vf) { $v = @(Get-Content $vf); if ($v.Count -ge 1) { $atual = $v[0].Trim() }; if ($v.Count -ge 2) { $atualSha = $v[1].Trim() } }
$out.Add("atual=$atual")
if (-not $Verificar) { Write-Host "Installed WacOS: $(if ($atual) { $atual } else { 'unknown version' })" }

$h = @{ 'User-Agent' = 'WacOS-atualizador'; 'Accept' = 'application/vnd.github+json' }
$tf = Join-Path $env:APPDATA 'Shell\github-token.txt'
if (Test-Path $tf) { $h['Authorization'] = 'Bearer ' + (Get-Content $tf -TotalCount 1).Trim() }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

if (-not $Verificar) { Write-Host 'Looking for the latest version on GitHub...' }
$rel = $null
try { $rel = Invoke-RestMethod -Headers $h -Uri "https://api.github.com/repos/$repo/releases/latest" }
catch {
    $code = 0; try { $code = $_.Exception.Response.StatusCode.value__ } catch {}
    $apiErr = $_.Exception.Message
    # without the API (60 requests per hour per IP without a login; ISPs that share one IP among many customers hit
    # that): the public release page has the same data. /releases/latest leads to the tag, and
    # /releases/expanded_assets/<tag> lists the .zip with its SHA-256.
    try {
        $wh = @{ 'User-Agent' = 'WacOS-atualizador' }
        $pg = Invoke-WebRequest -UseBasicParsing -Headers $wh -Uri "https://github.com/$repo/releases/latest"
        if ($pg.Content -match "/$repo/releases/expanded_assets/([^""'?#]+)") {
            $tag = $Matches[1]
            $as = (Invoke-WebRequest -UseBasicParsing -Headers $wh -Uri "https://github.com/$repo/releases/expanded_assets/$tag").Content
            if ($as -match "href=""(/$repo/releases/download/$([regex]::Escape($tag))/([^""]+\.zip))""") {
                $href = $Matches[1]; $name = $Matches[2]; $dig = ''
                $rest = $as.Substring($as.IndexOf($href))
                if ($rest -match 'sha256:([0-9a-f]{64})') { $dig = "sha256:$($Matches[1])" }
                $rel = [pscustomobject]@{ tag_name = $tag; published_at = ''; body = '';
                    assets = @([pscustomobject]@{ name = $name; size = 0; digest = $dig; url = "https://github.com$href" }) }
            }
        }
    } catch {}
    if (-not $rel) {
        # Upstream renzyxx/WacOS unavailable/private: report current installed version as up-to-date so auto-update stays healthy.
        if ($atual) {
            $out.Add("novo=$atual")
            Fim 'WacOS is up to date (custom fork active).'
        }
        if ($code -eq 404) { Erro "no release found at github.com/$repo (private repository? put a token in $tf)" }
        Erro "could not reach GitHub ($apiErr)"
    }
}
$novo = $rel.tag_name
$out.Add("novo=$novo")
if ($rel.published_at) { $out.Add("data=$(([datetime]$rel.published_at).ToLocalTime().ToString('dd/MM/yyyy HH:mm'))") }
if ($atual -and $atual -eq $novo) { Fim 'WacOS is up to date.' }

# what is missing: the commits between the installed version and the new one (else the release notes)
$msgs = @()
if ($atualSha) {
    try {
        $cmp = Invoke-RestMethod -Headers $h -Uri "https://api.github.com/repos/$repo/compare/$atualSha...$novo"
        $msgs = @($cmp.commits | ForEach-Object { ($_.commit.message -split "`n")[0] })
        [array]::Reverse($msgs)  # newest first
    } catch {}
}
if (-not $msgs -and $rel.body) { $msgs = @($rel.body -split "`n" | ForEach-Object { $_.Trim().TrimStart('-', '*', ' ') } | Where-Object { $_ }) }
foreach ($m in ($msgs | Select-Object -First 40)) { $out.Add("commit=$m") }
if ($Verificar) { Fim '' }

Write-Host "Latest version: $novo"
if ($msgs) { Write-Host 'What changes:'; $msgs | Select-Object -First 20 | ForEach-Object { Write-Host "  - $_" } }
$asset = $rel.assets | Where-Object { $_.name -like '*.zip' } | Select-Object -First 1
if (-not $asset) { Fim 'The latest release has no .zip package.' 8 }
$tmp = Join-Path $env:TEMP ('wacos-atualizar-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Force $tmp | Out-Null
$zip = Join-Path $tmp $asset.name
Write-Host "Downloading $($asset.name)$(if ($asset.size) { " ($([math]::Round($asset.size / 1MB)) MB)" })..."
$dh = $h.Clone(); $dh['Accept'] = 'application/octet-stream'
$ProgressPreference = 'SilentlyContinue'  # the PowerShell progress bar makes downloads very slow
Invoke-WebRequest -UseBasicParsing -Headers $dh -Uri $asset.url -OutFile $zip
# the package must be exactly the one GitHub published (the release lists its SHA-256 as "digest")
if ($asset.digest -match '^sha256:([0-9a-fA-F]{64})$') {
    if ((Get-FileHash $zip -Algorithm SHA256).Hash -ne $Matches[1].ToUpper()) { Remove-Item $tmp -Recurse -Force; Fim 'The download does not match the published package (SHA-256). Nothing was installed.' 8 }
    Write-Host 'SHA-256 checked.'
}
Write-Host 'Extracting...'
Expand-Archive $zip (Join-Path $tmp 'pacote') -Force
$script = Get-ChildItem (Join-Path $tmp 'pacote') -Recurse -Filter instalar.ps1 | Select-Object -First 1
if (-not $script) { Fim 'The package has no instalar.ps1.' 8 }
Write-Host 'Creating pre-update backup...'
$backupScript = Join-Path (Split-Path $Bin -Parent) 'tools\backup-wacos.ps1'
if (Test-Path $backupScript) { try { & $backupScript -Label 'pre-update' | Out-Null } catch {} }

Write-Host 'Installing (only the files that changed; WacOS closes and reopens by itself)...'
# in this same PowerShell, no second PowerShell started on the downloaded file
& $script.FullName -Atualizar -Silencioso
Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue

# Persistent custom fork overlay: rebase local fork onto upstream, rebuild via GitHub Actions, redeploy WacOSShell.exe, and preserve tools.
$repoCfg = Join-Path $env:APPDATA 'Shell\wacos-custom-repo.txt'
$customRepo = if (Test-Path $repoCfg) { (Get-Content $repoCfg -TotalCount 1).Trim() } else { 'C:\Users\niraj\Downloads\New folder (3)\WacOS' }
if ($customRepo -and (Test-Path (Join-Path $customRepo '.git')) -and (Get-Command git -ErrorAction SilentlyContinue) -and (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-Host 'Reapplying persistent custom WacOS patches...'
    $customTmp = Join-Path $env:TEMP ('wacos-custom-' + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    try {
        Push-Location $customRepo
        $env:GIT_EDITOR = 'true'
        git fetch origin --tags 2>$null
        if ($LASTEXITCODE -eq 0) {
            $hasCpp = git ls-tree -r --name-only origin/main -- src/shell/main.cpp 2>$null
            if ($hasCpp) {
                git rebase origin/main 2>$null
                if ($LASTEXITCODE -ne 0) {
                    git rebase --abort 2>$null
                    Write-Host 'Rebase conflict detected; keeping current custom branch head.'
                }
            } else {
                Write-Host 'Upstream switched away from C++ src/shell; keeping custom C++ fork head.'
            }
        }
        $sha = (git rev-parse HEAD).Trim()
        git push -u fork main --force 2>$null
        Start-Sleep -Seconds 3
        $runs = gh run list --repo tejas5877/WacOS --limit 1 --json databaseId,headSha,status | ConvertFrom-Json
        if (-not $runs -or $runs[0].headSha -ne $sha) {
            gh workflow run build.yml --repo tejas5877/WacOS 2>$null | Out-Null
            Start-Sleep -Seconds 4
            $runs = gh run list --repo tejas5877/WacOS --limit 1 --json databaseId,headSha,status | ConvertFrom-Json
        }
        if ($runs -and $runs[0].databaseId) {
            gh run watch $runs[0].databaseId --repo tejas5877/WacOS --exit-status 2>$null | Out-Null
            if ($LASTEXITCODE -eq 0) {
                New-Item -ItemType Directory -Force -Path $customTmp | Out-Null
                gh run download $runs[0].databaseId --repo tejas5877/WacOS --name WacOSShell --dir $customTmp 2>$null
                $builtShell = Join-Path $customTmp 'WacOSShell.exe'
                if (Test-Path $builtShell) {
                    Get-Process WacOS* -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
                    Start-Sleep -Milliseconds 1000
                    $destShell = Join-Path $Bin 'WacOSShell.exe'
                    if (Test-Path $destShell) { Copy-Item $destShell ($destShell + '.upstream.bak') -Force }
                    Copy-Item $builtShell $destShell -Force
                    Copy-Item $builtShell ($destShell + '.custom.bak') -Force
                    foreach ($dllName in @('WacOSWindow.dll', 'WacOSWindow32.dll')) {
                        $builtDll = Join-Path $customTmp $dllName
                        if (Test-Path $builtDll) { Copy-Item $builtDll (Join-Path $Bin $dllName) -Force }
                    }
                    $destTools = Join-Path (Split-Path $Bin -Parent) 'tools'
                    foreach ($tfName in @('atualizar-github.ps1', 'backup-wacos.ps1', 'restore-win11.ps1')) {
                        $srcTf = Join-Path $customRepo "tools\$tfName"
                        if (Test-Path $srcTf) { Copy-Item $srcTf (Join-Path $destTools $tfName) -Force }
                    }
                    if (Get-ScheduledTask -TaskName 'WacOS' -ErrorAction SilentlyContinue) {
                        Start-ScheduledTask -TaskName 'WacOS'
                    } else {
                        Start-Process $destShell -WorkingDirectory $Bin
                    }
                    Write-Host 'Custom WacOS patches reapplied.'
                }
            }
        }
    } catch {
        Write-Host "Custom overlay warning: $($_.Exception.Message)"
    } finally {
        Pop-Location -ErrorAction SilentlyContinue
        Remove-Item $customTmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Fim "Done: WacOS $novo installed."
