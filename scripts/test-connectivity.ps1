#requires -Version 5.1
[CmdletBinding()]
param([ValidateRange(1, 60)][int]$TimeoutSeconds = 5)

$ErrorActionPreference = 'Stop'
$config = Join-Path $PSScriptRoot '..\branding\config.toml'
$inServer = $false
$endpoints = @{}
foreach ($line in Get-Content -Encoding UTF8 -LiteralPath $config) {
    if ($line -match '^\s*\[([^\]]+)\]') {
        $inServer = $Matches[1] -ceq 'server'
    } elseif ($inServer -and $line -match '^\s*(id|relay)\s*=\s*"([^"]+)"\s*(?:#.*)?$') {
        $name, $address = $Matches[1], $Matches[2]
        if ($address -notmatch '^(?:\[[0-9a-fA-F:]+\]|[A-Za-z0-9.-]+):\d+$') {
            throw "Endereço inválido em server.$name no arquivo $config"
        }
        $endpoints[$name] = [uri]("tcp://" + $address)
    }
}
if (!$endpoints.id -or $endpoints.id.Port -lt 2 -or !$endpoints.relay -or $endpoints.relay.Port -lt 1) {
    throw 'Informe os endereços de ID e relay com host e porta em branding/config.toml.'
}

$ports = @(
    @{ Name = 'Tipo de NAT'; Endpoint = $endpoints.id; Port = $endpoints.id.Port - 1 }
    @{ Name = 'Servidor de ID'; Endpoint = $endpoints.id; Port = $endpoints.id.Port }
    @{ Name = 'Relay'; Endpoint = $endpoints.relay; Port = $endpoints.relay.Port }
)
$failed = $false
$dns = @{}
foreach ($target in $ports) {
    $domain = $target.Endpoint.DnsSafeHost
    if (!$dns.ContainsKey($domain)) {
        try {
            $dns[$domain] = @([System.Net.Dns]::GetHostAddresses($domain))
            if (!$dns[$domain].Count) { throw 'Nenhum endereço retornado.' }
            Write-Host "DNS $domain -> $($dns[$domain] -join ', ')"
        } catch {
            Write-Host "Falha de DNS para $domain. $($_.Exception.GetBaseException().Message)"
            $dns[$domain] = @()
            $failed = $true
        }
    }
    $connected = $false
    foreach ($ip in $dns[$domain]) {
        $client = [System.Net.Sockets.TcpClient]::new($ip.AddressFamily)
        try {
            $attempt = $client.ConnectAsync($ip, [int]$target.Port)
            if (!$attempt.Wait([TimeSpan]::FromSeconds($TimeoutSeconds))) {
                throw "Tempo limite de $TimeoutSeconds s."
            }
            $null = $attempt.GetAwaiter().GetResult()
            Write-Host "TCP $($target.Port) [$($target.Name)] em $ip aceitou conexão."
            $connected = $true
        } catch {
            Write-Host "TCP $($target.Port) [$($target.Name)] em $ip falhou. $($_.Exception.GetBaseException().Message)"
        } finally {
            $client.Dispose()
        }
    }
    if (!$connected) { $failed = $true }
}
Write-Host "UDP $($endpoints.id.Port) e autenticação exigem um registro real pelo cliente e uma sessão consentida. Este diagnóstico verifica DNS e abertura TCP."
if ($failed) { exit 1 }
