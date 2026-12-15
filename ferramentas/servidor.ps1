<#
  LEGADO - servidor local para testar o jogo no navegador
  Uso:  powershell -ExecutionPolicy Bypass -File ferramentas\servidor.ps1
  Depois abra: http://localhost:8080/
  Com -Abrir, ja abre o navegador sozinho (usado pelo "Testar LEGADO.bat").
  (Ctrl+C ou fechar a janela para parar)
#>
param([int]$Porta = 8080, [switch]$Abrir)

$raiz = Split-Path $PSScriptRoot -Parent
$tipos = @{
  '.html' = 'text/html; charset=utf-8'; '.js' = 'text/javascript; charset=utf-8'; '.json' = 'application/json'
  '.css' = 'text/css'; '.png' = 'image/png'; '.jpg' = 'image/jpeg'; '.svg' = 'image/svg+xml'; '.webp' = 'image/webp'
  '.mp3' = 'audio/mpeg'; '.ogg' = 'audio/ogg'; '.wav' = 'audio/wav'; '.m4a' = 'audio/mp4'; '.txt' = 'text/plain; charset=utf-8'
}

$l = New-Object Net.HttpListener
$l.Prefixes.Add("http://localhost:$Porta/")
$url = "http://localhost:$Porta/"
try { $l.Start() } catch {
  # porta ocupada = o servidor ja esta aberto em outra janela; so abre o navegador
  Write-Host "Servidor ja estava rodando em $url"
  if ($Abrir) { Start-Process $url }
  exit
}
Write-Host ""
Write-Host "  LEGADO rodando em $url"
Write-Host "  Deixe esta janela aberta enquanto testa. Feche para desligar."
Write-Host ""
if ($Abrir) { Start-Process $url }

try {
  while ($l.IsListening) {
    $c = $l.GetContext()
    $res = $c.Response
    try {
      $rel = [Uri]::UnescapeDataString($c.Request.Url.AbsolutePath).TrimStart('/')
      if ($rel -match '\.\.') { $res.StatusCode = 403; continue }
      # conversor de sprites (ferramentas/converter-webp.html): grava o .webp feito pelo navegador.
      # So aceita .webp e .png dentro de assets/ e so de quem esta nesta maquina (retratos: preparar-retratos.html)
      if ($c.Request.HttpMethod -eq 'POST' -and $rel.StartsWith('__salvar/')) {
        $alvo = $rel.Substring(9)
        if (-not $c.Request.IsLocal -or -not $alvo.StartsWith('assets/') -or -not ($alvo.EndsWith('.webp') -or $alvo.EndsWith('.png'))) { $res.StatusCode = 403; continue }
        $dest = '\\?\' + $raiz + '\' + ($alvo -replace '/', '\')
        $ms = New-Object IO.MemoryStream; $c.Request.InputStream.CopyTo($ms)
        [IO.File]::WriteAllBytes($dest, $ms.ToArray()); $res.StatusCode = 204; continue
      }
      if ($rel -eq '' -or $rel.EndsWith('/')) { $rel += 'index.html' }
      # prefixo \\?\ permite caminhos com mais de 260 caracteres
      $arq = '\\?\' + $raiz + '\' + ($rel -replace '/', '\')
      if ([IO.File]::Exists($arq)) {
        $bytes = [IO.File]::ReadAllBytes($arq)
        $ext = [IO.Path]::GetExtension($rel).ToLower()
        $res.ContentType = if ($tipos[$ext]) { $tipos[$ext] } else { 'application/octet-stream' }
        $res.Headers.Add('Cache-Control', 'no-store')
        $res.ContentLength64 = $bytes.Length
        if ($c.Request.HttpMethod -ne 'HEAD') { $res.OutputStream.Write($bytes, 0, $bytes.Length) }
      } else { $res.StatusCode = 404 }
    } catch { Write-Host "erro em $($c.Request.Url): $_" }
    finally { try { $res.Close() } catch {} }
  }
} finally { $l.Stop() }
