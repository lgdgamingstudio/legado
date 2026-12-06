<#
  LEGADO - converte um .wav em .m4a (AAC) com o conversor do próprio Windows (sem ffmpeg)
  Uso: powershell -ExecutionPolicy Bypass -File ferramentas\converter-m4a.ps1 -entrada C:\pasta\musica.wav -saida C:\pasta\musica.m4a  (caminho completo com barra invertida: o conversor do Windows não aceita /)
  Depois rode: node ferramentas/m4a-inicio-rapido.js assets/musica/musica.m4a (índice no começo: toca enquanto baixa)
  Silêncio no começo: node ferramentas/wav-cortar-silencio.js entrada.wav cortado.wav (antes de converter)
#>
param($entrada, $saida)
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | ? { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
function Esperar($op, [Type]$tipo) { $t = $asTask.MakeGenericMethod($tipo).Invoke($null, @($op)); $t.Wait(-1) | Out-Null; $t.Result }
$asTaskAcao = ([System.WindowsRuntimeSystemExtensions].GetMethods() | ? { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' })[0]
$asTaskProg = ([System.WindowsRuntimeSystemExtensions].GetMethods() | ? { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncActionWithProgress`1' })[0]
[Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime] | Out-Null
[Windows.Media.Transcoding.MediaTranscoder, Windows.Media.Transcoding, ContentType = WindowsRuntime] | Out-Null
[Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media.MediaProperties, ContentType = WindowsRuntime] | Out-Null
$arqIn = Esperar ([Windows.Storage.StorageFile]::GetFileFromPathAsync($entrada)) ([Windows.Storage.StorageFile])
$pasta = Esperar ([Windows.Storage.StorageFolder]::GetFolderFromPathAsync((Split-Path $saida -Parent))) ([Windows.Storage.StorageFolder])
$arqOut = Esperar ($pasta.CreateFileAsync((Split-Path $saida -Leaf), [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])
$perfil = [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateM4a([Windows.Media.MediaProperties.AudioEncodingQuality]::Medium)
$tr = New-Object Windows.Media.Transcoding.MediaTranscoder
$prep = Esperar ($tr.PrepareFileTranscodeAsync($arqIn, $arqOut, $perfil)) ([Windows.Media.Transcoding.PrepareTranscodeResult])
if (-not $prep.CanTranscode) { throw "nao da pra converter: $($prep.FailureReason)" }
$t = $asTaskProg.MakeGenericMethod([double]).Invoke($null, @($prep.TranscodeAsync())); $t.Wait(-1) | Out-Null
"ok -> $saida  ($([math]::Round((Get-Item $saida).Length/1MB,2)) MB)"
