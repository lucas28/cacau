<# 
    YouTube block/unblock via Windows hosts
    Usage:
      .\hosts_youtube_toggle.ps1 enable
      .\hosts_youtube_toggle.ps1 disable
      .\hosts_youtube_toggle.ps1 status
      .\hosts_youtube_toggle.ps1 toggle
#>

[CmdletBinding(PositionalBinding=$true)]
param(
    [Parameter(Position=0)]
    [ValidateSet('enable','disable','status','toggle')]
    [string]$Action = 'status'
)

function Test-IsElevated {
    $currentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentIdentity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Ensure-Elevation {
    if (-not (Test-IsElevated)) {
        $psPath = (Get-Process -Id $PID).Path
        $argList = @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-File', "`"$PSCommandPath`"",
            $Action
        )
        Start-Process -FilePath $psPath -ArgumentList $argList -Verb RunAs | Out-Null
        exit
    }
}

Ensure-Elevation

$HostsPath   = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$MarkerStart = '# >>> YT_BLOCK_START'
$MarkerEnd   = '# <<< YT_BLOCK_END'
$BlockBody = @'
0.0.0.0 youtube.com
0.0.0.0 www.youtube.com
0.0.0.0 m.youtube.com
0.0.0.0 youtubei.googleapis.com
0.0.0.0 i.ytimg.com
0.0.0.0 s.ytimg.com
0.0.0.0 yt3.ggpht.com
0.0.0.0 youtube-nocookie.com
0.0.0.0 www.youtube-nocookie.com
::1 youtube.com
::1 www.youtube.com
::1 m.youtube.com
::1 youtubei.googleapis.com
::1 i.ytimg.com
::1 s.ytimg.com
::1 yt3.ggpht.com
::1 youtube-nocookie.com
::1 www.youtube-nocookie.com
'@
$Block = @"
$MarkerStart
$BlockBody
$MarkerEnd
"@

function Get-HostsContent {
    if (-not (Test-Path -LiteralPath $HostsPath)) {
        throw "Arquivo hosts não encontrado em $HostsPath"
    }
    $c = Get-Content -LiteralPath $HostsPath -Raw -ErrorAction Stop
    if ($null -eq $c) { return '' }
    return [string]$c
}

function Write-HostsContent([string]$content) {
    # Preserva formato simples do hosts; ASCII é suficiente
    Set-Content -LiteralPath $HostsPath -Value $content -Encoding Ascii -NoNewline
}

function Ensure-HostsWritable {
    try {
        $item = Get-Item -LiteralPath $HostsPath -ErrorAction Stop
        if ($item.Attributes -band [IO.FileAttributes]::ReadOnly) {
            attrib -R $HostsPath | Out-Null
        }
    } catch {
        Write-Warning "Não foi possível ajustar atributos do hosts: $($_.Exception.Message)"
    }
}

function Backup-Hosts {
    $timestamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $backupPath = "$HostsPath.$timestamp.bak"
    Copy-Item -LiteralPath $HostsPath -Destination $backupPath -Force
    return $backupPath
}

function Get-BlockRegex {
    # region incluindo possíveis quebras de linha adjacentes
    return [regex]'(?s)\r?\n?# >>> YT_BLOCK_START.*?# <<< YT_BLOCK_END\r?\n?'
}

function Has-Block {
    $content = Get-HostsContent
    return ($content -match [regex]::Escape($MarkerStart))
}

function Enable-Block {
    $content = Get-HostsContent
    Ensure-HostsWritable
    $backup = Backup-Hosts
    $regex = Get-BlockRegex
    if ($content -match $regex) {
        # Atualiza o bloco para a versão atual
        $newContent = $regex.Replace($content, "`r`n$Block`r`n")
    } elseif ($content.TrimEnd().Length -gt 0) {
        $newContent = $content.TrimEnd() + "`r`n`r`n$Block`r`n"
    } else {
        $newContent = "$Block`r`n"
    }
    Write-HostsContent $newContent
    Write-Verbose "Backup criado em: $backup"

    # Validação pós-escrita
    $written = Get-HostsContent
    if ($written -notmatch [regex]::Escape($MarkerStart)) {
        throw "Falha ao escrever o bloco no hosts. Verifique permissões e antivírus."
    }
}

function Disable-Block {
    $content = Get-HostsContent
    Ensure-HostsWritable
    $backup = Backup-Hosts
    $regex = Get-BlockRegex
    $newContent = $regex.Replace($content, "`r`n")
    $newContent = $newContent.Trim() + "`r`n"
    Write-HostsContent $newContent
    Write-Verbose "Backup criado em: $backup"
}

function Flush-Dns {
    try {
        ipconfig /flushdns | Out-Null
    } catch {
        Write-Warning "Falha ao executar ipconfig /flushdns: $($_.Exception.Message)"
    }
    try {
        if (Get-Command Clear-DnsClientCache -ErrorAction SilentlyContinue) {
            Clear-DnsClientCache | Out-Null
        }
    } catch {
        # silencioso
    }
}

function Show-Status {
    if (Has-Block) {
        Write-Host "Status: BLOQUEADO (bloco presente no hosts)" -ForegroundColor Green
    } else {
        Write-Host "Status: DESBLOQUEADO (sem bloco no hosts)" -ForegroundColor Yellow
    }
}

try {
    switch ($Action) {
        'enable' {
            if (Has-Block) {
                Write-Host "Já está bloqueado. Atualizando bloco..." -ForegroundColor Cyan
            } else {
                Write-Host "Ativando bloqueio do YouTube via hosts..." -ForegroundColor Cyan
            }
            Enable-Block
            Flush-Dns
            Show-Status
        }
        'disable' {
            if (-not (Has-Block)) {
                Write-Host "Já está desbloqueado (bloco não encontrado)." -ForegroundColor Yellow
            } else {
                Write-Host "Desativando bloqueio do YouTube via hosts..." -ForegroundColor Cyan
                Disable-Block
                Flush-Dns
            }
            Show-Status
        }
        'toggle' {
            if (Has-Block) {
                Write-Host "Alternando para DESBLOQUEADO..." -ForegroundColor Cyan
                Disable-Block
            } else {
                Write-Host "Alternando para BLOQUEADO..." -ForegroundColor Cyan
                Enable-Block
            }
            Flush-Dns
            Show-Status
        }
        'status' {
            Show-Status
        }
    }
} catch {
    Write-Error $_.Exception.Message
    exit 1
}

exit 0

