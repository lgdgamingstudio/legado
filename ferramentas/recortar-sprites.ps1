<#
  LEGADO - recortador de sprite sheets
  Uso:  powershell -ExecutionPolicy Bypass -File ferramentas\recortar-sprites.ps1 -Personagem natsu

  Para cada pasta frames\<animacao>\ que tiver um _sheet.jpg/_sheet.png:
   - detecta a cor de fundo pelos cantos da imagem e remove (fica transparente)
   - separa cada boneco da sheet (da esquerda pra direita)
   - aplica a escala da animacao (arquivo frames\escala.txt) para todas
     as animacoes ficarem do mesmo tamanho
   - salva <personagem>_<animacao>_01.png, _02.png ... todos do mesmo tamanho,
     alinhados pelo pe (mesma linha do chao e mesmo ponto central dos pes)
   - salva previas em frames\_preview\ e um comparativo de escala (_lineup.png)
   - gera frames\<personagem>.json com tamanho e ancora de cada animacao (pro jogo)
#>
param(
  [Parameter(Mandatory = $true)][string]$Personagem,
  [int]$Tolerancia = 60
)

$ErrorActionPreference = 'Stop'
$raiz = Split-Path $PSScriptRoot -Parent
$dirPersonagem = @("lutadores", "bosses") |
  ForEach-Object { Join-Path $raiz "assets\sprites\$_\$Personagem" } |
  Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $dirPersonagem) { throw "Personagem '$Personagem' nao encontrado em assets\sprites" }

$code = @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;

public static class LegadoSlicer {
  public static int LastW, LastH, LastAX, LastAY, LastN;

  class Comp { public List<int> Pix = new List<int>(); public int MinX = int.MaxValue, MinY = int.MaxValue, MaxX = -1, MaxY = -1; }

  static int[] Load(string path, out int w, out int h) {
    using (var src = new Bitmap(path)) {
      w = src.Width; h = src.Height;
      using (var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb)) {
        using (var g = Graphics.FromImage(bmp)) g.DrawImage(src, 0, 0, w, h);
        return Pixels(bmp);
      }
    }
  }

  static int[] Pixels(Bitmap bmp) {
    int w = bmp.Width, h = bmp.Height;
    var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
    var px = new int[w * h];
    for (int y = 0; y < h; y++) Marshal.Copy(IntPtr.Add(d.Scan0, y * d.Stride), px, y * w, w);
    bmp.UnlockBits(d);
    return px;
  }

  static Bitmap ToBitmap(int[] px, int w, int h) {
    var bmp = new Bitmap(w, h, PixelFormat.Format32bppArgb);
    var d = bmp.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.WriteOnly, PixelFormat.Format32bppArgb);
    for (int y = 0; y < h; y++) Marshal.Copy(px, y * w, IntPtr.Add(d.Scan0, y * d.Stride), w);
    bmp.UnlockBits(d);
    return bmp;
  }

  static Bitmap Resize(Bitmap src, int w, int h) {
    var dst = new Bitmap(w, h, PixelFormat.Format32bppArgb);
    using (var g = Graphics.FromImage(dst)) {
      g.InterpolationMode = InterpolationMode.HighQualityBicubic;
      g.PixelOffsetMode = PixelOffsetMode.HighQuality;
      g.CompositingMode = CompositingMode.SourceCopy;
      using (var ia = new ImageAttributes()) {
        ia.SetWrapMode(WrapMode.TileFlipXY);
        g.DrawImage(src, new Rectangle(0, 0, w, h), 0, 0, src.Width, src.Height, GraphicsUnit.Pixel, ia);
      }
    }
    return dst;
  }

  public static string Process(string inPath, string prefix, string previewPath, int tol, double scale) {
    int w, h;
    int[] px = Load(inPath, out w, out h);

    // cor de fundo = media dos 4 cantos
    long sr = 0, sg = 0, sb = 0; int n = 0; int cs = 12;
    int[,] corners = { { 0, 0 }, { w - cs, 0 }, { 0, h - cs }, { w - cs, h - cs } };
    for (int c = 0; c < 4; c++)
      for (int dy = 0; dy < cs; dy++)
        for (int dx = 0; dx < cs; dx++) {
          int p = px[(corners[c, 1] + dy) * w + corners[c, 0] + dx];
          sr += (p >> 16) & 255; sg += (p >> 8) & 255; sb += p & 255; n++;
        }
    int br = (int)(sr / n), bgc = (int)(sg / n), bb = (int)(sb / n);

    // mascara: o que nao e fundo
    var fg = new bool[w * h];
    int tol2 = tol * tol;
    for (int i = 0; i < px.Length; i++) {
      int p = px[i];
      int dr = ((p >> 16) & 255) - br, dg = ((p >> 8) & 255) - bgc, db = (p & 255) - bb;
      fg[i] = dr * dr + dg * dg + db * db > tol2;
    }

    // componentes conectados (8 vizinhos)
    var label = new int[w * h];
    var queue = new int[w * h];
    var comps = new List<Comp>();
    for (int i = 0; i < px.Length; i++) {
      if (!fg[i] || label[i] != 0) continue;
      var comp = new Comp();
      int id = comps.Count + 1;
      int qh = 0, qt = 0;
      queue[qt++] = i; label[i] = id;
      while (qh < qt) {
        int q = queue[qh++];
        int x = q % w, y = q / w;
        comp.Pix.Add(q);
        if (x < comp.MinX) comp.MinX = x; if (x > comp.MaxX) comp.MaxX = x;
        if (y < comp.MinY) comp.MinY = y; if (y > comp.MaxY) comp.MaxY = y;
        for (int oy = -1; oy <= 1; oy++)
          for (int ox = -1; ox <= 1; ox++) {
            int nx = x + ox, ny = y + oy;
            if (nx < 0 || ny < 0 || nx >= w || ny >= h) continue;
            int ni = ny * w + nx;
            if (fg[ni] && label[ni] == 0) { label[ni] = id; queue[qt++] = ni; }
          }
      }
      comps.Add(comp);
    }

    int maxArea = 0;
    foreach (var c in comps) if (c.Pix.Count > maxArea) maxArea = c.Pix.Count;
    var frames = new List<Comp>();
    var small = new List<Comp>();
    foreach (var c in comps) {
      if (c.Pix.Count >= maxArea * 0.15) frames.Add(c);
      else if (c.Pix.Count >= 15) small.Add(c);
    }
    frames.Sort((a, b) => (a.MinX + a.MaxX).CompareTo(b.MinX + b.MaxX));

    // pedacinhos soltos vao pro boneco mais proximo
    int lost = 0;
    foreach (var s in small) {
      int cx = (s.MinX + s.MaxX) / 2, cy = (s.MinY + s.MaxY) / 2;
      Comp best = null; int bestD = int.MaxValue;
      foreach (var f in frames) {
        int dx = cx < f.MinX ? f.MinX - cx : (cx > f.MaxX ? cx - f.MaxX : 0);
        int dy = cy < f.MinY ? f.MinY - cy : (cy > f.MaxY ? cy - f.MaxY : 0);
        if (dx + dy < bestD) { bestD = dx + dy; best = f; }
      }
      if (best != null && bestD <= 12) {
        best.Pix.AddRange(s.Pix);
        if (s.MinX < best.MinX) best.MinX = s.MinX; if (s.MaxX > best.MaxX) best.MaxX = s.MaxX;
        if (s.MinY < best.MinY) best.MinY = s.MinY; if (s.MaxY > best.MaxY) best.MaxY = s.MaxY;
      } else lost++;
    }

    // ancora = centro dos pes (8% de baixo do boneco)
    var anchor = new int[frames.Count];
    int L = 0, R = 0, H = 0;
    for (int k = 0; k < frames.Count; k++) {
      var f = frames[k];
      int band = f.MaxY - (int)((f.MaxY - f.MinY) * 0.08);
      long sx = 0; int cnt = 0;
      foreach (int p in f.Pix) if (p / w >= band) { sx += p % w; cnt++; }
      anchor[k] = cnt > 0 ? (int)(sx / cnt) : (f.MinX + f.MaxX) / 2;
      L = Math.Max(L, anchor[k] - f.MinX);
      R = Math.Max(R, f.MaxX - anchor[k]);
      H = Math.Max(H, f.MaxY - f.MinY + 1);
    }
    int W = L + R + 1;
    int SW = Math.Max(1, (int)Math.Round(W * scale)), SH = Math.Max(1, (int)Math.Round(H * scale));
    int SL = (int)Math.Round(L * scale);

    var log = new StringBuilder();
    log.AppendFormat("{0} frames | escala {1:0.00} | quadro {2}x{3} | alturas:", frames.Count, scale, SW, SH);
    var outs = new List<int[]>();
    for (int k = 0; k < frames.Count; k++) {
      var f = frames[k];
      var o = new int[W * H];
      foreach (int p in f.Pix) {
        int x = p % w, y = p / w;
        o[(y - f.MaxY + H - 1) * W + (x - anchor[k] + L)] = px[p] | unchecked((int)0xFF000000);
      }
      using (var b = ToBitmap(o, W, H))
      using (var sbmp = Resize(b, SW, SH)) {
        sbmp.Save(string.Format("{0}_{1:00}.png", prefix, k + 1), ImageFormat.Png);
        outs.Add(Pixels(sbmp));
      }
      log.Append(" " + (int)Math.Round((f.MaxY - f.MinY + 1) * scale));
    }
    if (lost > 0) log.AppendFormat(" | {0} pedacos descartados", lost);
    LastW = SW; LastH = SH; LastAX = SL; LastAY = SH - 1; LastN = frames.Count;

    // previa: frames lado a lado em fundo cinza, linha do chao e linha da ancora
    if (frames.Count > 0) {
      int gap = 16, PW = frames.Count * SW + (frames.Count + 1) * gap, PH = SH + 2 * gap;
      var pv = new int[PW * PH];
      for (int i = 0; i < pv.Length; i++) pv[i] = unchecked((int)0xFF6E6E6E);
      for (int k = 0; k < outs.Count; k++) {
        int ox0 = gap + k * (SW + gap);
        for (int y = gap; y < gap + SH; y++) pv[y * PW + ox0 + SL] = unchecked((int)0xFF00C8FF);
        Blend(pv, PW, outs[k], SW, SH, ox0, gap);
      }
      for (int x = 0; x < PW; x++) pv[(gap + SH) * PW + x] = unchecked((int)0xFFFF3030);
      using (var b = ToBitmap(pv, PW, PH)) b.Save(previewPath, ImageFormat.Png);
    }
    return log.ToString();
  }

  static void Blend(int[] dst, int DW, int[] src, int sw, int sh, int ox, int oy) {
    for (int y = 0; y < sh; y++)
      for (int x = 0; x < sw; x++) {
        int v = src[y * sw + x]; int a = (v >> 24) & 255;
        if (a == 0) continue;
        int di = (y + oy) * DW + x + ox; int d = dst[di];
        int r = (((v >> 16) & 255) * a + ((d >> 16) & 255) * (255 - a)) / 255;
        int g = (((v >> 8) & 255) * a + ((d >> 8) & 255) * (255 - a)) / 255;
        int b = ((v & 255) * a + (d & 255) * (255 - a)) / 255;
        dst[di] = unchecked((int)0xFF000000) | (r << 16) | (g << 8) | b;
      }
  }

  // comparativo: 1o frame de cada animacao lado a lado no mesmo chao
  public static void Lineup(string[] paths, string outPath, int guide) {
    var imgs = new List<int[]>(); var ws = new List<int>(); var hs = new List<int>();
    int PW = 16, PH = 0;
    foreach (var p in paths) {
      using (var b = new Bitmap(p)) { imgs.Add(Pixels(b)); ws.Add(b.Width); hs.Add(b.Height); PW += b.Width + 16; PH = Math.Max(PH, b.Height); }
    }
    PH += 32;
    var pv = new int[PW * PH];
    for (int i = 0; i < pv.Length; i++) pv[i] = unchecked((int)0xFF6E6E6E);
    int ground = PH - 16;
    for (int x = 0; x < PW; x++) { pv[ground * PW + x] = unchecked((int)0xFFFF3030); if (ground - guide >= 0) pv[(ground - guide) * PW + x] = unchecked((int)0xFF30FF30); }
    int ox = 16;
    for (int k = 0; k < imgs.Count; k++) { Blend(pv, PW, imgs[k], ws[k], hs[k], ox, ground - hs[k]); ox += ws[k] + 16; }
    using (var b = ToBitmap(pv, PW, PH)) b.Save(outPath, ImageFormat.Png);
  }
}
'@
Add-Type -TypeDefinition $code -ReferencedAssemblies System.Drawing

$dirFrames = Join-Path $dirPersonagem "frames"
$dirPreview = Join-Path $dirFrames "_preview"
New-Item -ItemType Directory -Force $dirPreview | Out-Null

# escalas por animacao (arquivo editavel: animacao=fator)
$escalas = @{}
$arqEscala = Join-Path $dirFrames "escala.txt"
if (Test-Path $arqEscala) {
  Get-Content $arqEscala | Where-Object { $_ -match '^\s*([\w-]+)\s*=\s*([\d.]+)' } | ForEach-Object {
    $escalas[$Matches[1]] = [double]::Parse($Matches[2], [Globalization.CultureInfo]::InvariantCulture)
  }
}

$meta = [ordered]@{}
$primeiros = @()
Get-ChildItem $dirFrames -Directory | Where-Object { $_.Name -ne "_preview" } | ForEach-Object {
  $anim = $_.Name
  $sheet = Get-ChildItem $_.FullName -File | Where-Object { $_.BaseName -eq "_sheet" } | Select-Object -First 1
  if (-not $sheet) { return }
  Get-ChildItem $_.FullName -Filter "$Personagem`_$anim`_*.png" | Remove-Item -Confirm:$false
  $esc = 1.0; if ($escalas.ContainsKey($anim)) { $esc = $escalas[$anim] }
  $prefix = Join-Path $_.FullName "$Personagem`_$anim"
  $log = [LegadoSlicer]::Process($sheet.FullName, $prefix, (Join-Path $dirPreview "$anim.png"), $Tolerancia, $esc)
  "{0,-14} {1}" -f $anim, $log
  $meta[$anim] = [ordered]@{
    frames = [LegadoSlicer]::LastN; largura = [LegadoSlicer]::LastW; altura = [LegadoSlicer]::LastH
    ancoraX = [LegadoSlicer]::LastAX; ancoraY = [LegadoSlicer]::LastAY
  }
  $primeiros += "$prefix`_01.png"
}

$json = $meta | ConvertTo-Json -Depth 3
$json | Set-Content (Join-Path $dirFrames "$Personagem.json") -Encoding UTF8
# versao .js do mesmo dado: o jogo carrega mesmo abrindo o HTML direto (sem servidor)
"window.LEGADO_SPRITES = window.LEGADO_SPRITES || {};`r`nwindow.LEGADO_SPRITES['$Personagem'] = $json;" |
  Set-Content (Join-Path $dirFrames "$Personagem.js") -Encoding UTF8
if ($primeiros.Count -gt 0) { [LegadoSlicer]::Lineup([string[]]$primeiros, (Join-Path $dirPreview "_lineup.png"), 400) }
