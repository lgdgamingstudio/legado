<#
  Publica o LEGADO no site (GitHub Pages).

  Uso:  .\ferramentas\publicar.ps1 "o que mudou"

  Antes de subir, grava um numero de versao novo em versao.json. O jogo le esse
  arquivo sem cache e coloca o numero no endereco de todos os arquivos, entao
  quem abrir o link (ou o QR code) sempre recebe a versao nova, sem precisar de
  Ctrl+F5 nem guia anonima. O site atualiza mais ou menos 1 minuto depois.
#>
param([Parameter(Mandatory = $true)][string]$Mensagem)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
Set-Location $raiz

$versao = Get-Date -Format 'yyyyMMdd-HHmmss'
"{ `"v`": `"$versao`" }" | Set-Content (Join-Path $raiz 'versao.json') -Encoding ASCII

git add -A
# mensagem vai por arquivo: o PowerShell 5.1 quebra textos com aspas passados direto pro git
$arqMsg = [IO.Path]::GetTempFileName()
[IO.File]::WriteAllText($arqMsg, $Mensagem, (New-Object Text.UTF8Encoding $false))
git commit -F $arqMsg
$ok = $LASTEXITCODE -eq 0
Remove-Item $arqMsg -Confirm:$false
if (-not $ok) { throw 'git commit falhou' }
git push
if ($LASTEXITCODE -ne 0) { throw 'git push falhou' }
"Publicado: versao $versao (o site atualiza em ~1 minuto)"
